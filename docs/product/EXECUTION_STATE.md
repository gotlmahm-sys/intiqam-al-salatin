# EXECUTION_STATE.md — حالة التنفيذ المركزية وتسليم الجلسات

> **المشروع:** انتقام السلاطين – انتقام جديد (`intiqam_flutter`)  
> **المرجع المركزي للمنتج وتجربة المستخدم:** [`docs/product/INTIQAM_PRODUCT_MASTER_SPEC.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/INTIQAM_PRODUCT_MASTER_SPEC.md) (الأقسام 1–16؛ تتقدم عليه القرارات الصريحة الأحدث في `DECISIONS_LOG.md`).  
> **القاعدة الحاكمة:** مشروع «انتقام جديد» فقط — لا تخلط مع Legendary، لا تمس Supabase Live، لا تفعّل تسجيل الدخول الحقيقي الآن.  
> **بروتوكول الجلسة الجديدة:** عند كتابة `نفّذ الجلسة التالية`، اقرأ هذا الملف أولاً، ثم اقرأ متطلبات الجلسة المحددة فقط في [`docs/PLAYER_WORKSPACE_REQUIREMENTS.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/PLAYER_WORKSPACE_REQUIREMENTS.md)، واستدعِ المهارات المرتبطة بها فقط من `.agents/skills/`، ثم نفّذ وحدّث هذا الملف وتوقف عند نهاية الجلسة.

---

## الحالة الحالية (Current Status)
**المرحلة الرابعة (Phase 4) — غرفة عمليات المنسق + محرك الاستعلامات + ربط الحاسبات متعدد المعدلات — 28 ديسمبر 2026 (`2026.12.28-phase4`)**

- **إغلاق فجوة Phase 3 — ربط الحاسبات فعلياً:** تم ربط [training_calculator_screen.dart](file:///c:/Users/DELL/Desktop/انتقام جديد/lib/calculators/training_calculator_screen.dart) و[healing_calculator_screen.dart](file:///c:/Users/DELL/Desktop/انتقام جديد/lib/calculators/screens/healing_calculator_screen.dart) فعلياً بـ `executeAtomicMultiRateCalculation` (`confirm_calculation_v3`).
- **محرك الاستعلامات الرقمية والزمنية والمقارنات والقوالب ([coordinator_query_engine.dart](file:///c:/Users/DELL/Desktop/انتقام جديد/lib/war/services/coordinator_query_engine.dart)):**
  - استعلام `asOfUtc` تاريخي يمنع استخدام اللقطات المستقبلية ويميز المفقود (`null`) عن الصفر (`0`).
  - منع احتساب اللاعب مرتين عند تداخل المجموعات (`Set<String>`).
  - تجميع مستقل لكل نوع/رتبة جيش دون دمجها كمقياس قوة قتالية.
  - عقود القوالب الخمسة بدون نسخ بيانات اللاعبين (`PlayerSelectionTemplate`, `DataFieldsTemplate`, `StatsQueryTemplate`, `DisplayLayoutTemplate`, `LinkedCoordinatorTemplate`).
  - محرك مقارنة مشترك (`compareMetrics`) مع فرق عددي أولاً ونسبة اختيارية وتمييز التقديرات عن المؤكد.
- **قياس أداء فعلي:** استعلام 300 لاعب × 4 لقطات (`1200 snapshot`) نُفذ في **`19.34 ms`**.
- **التحقق:** `test/phase4_coordinator_query_and_multi_rate_test.dart` + `test/phase2_multi_rate_and_castle_info_test.dart` (**`7/7` ناجح**).
- **المرحلة التالية:** `Phase 5` — التقارير الشهرية والرسوم المتقدمة، الدخول الحقيقي، عزل المملكتين، وإغلاق `DEMO_MODE` للإطلاق.

---

## حالة الدفعة السابقة (`2026.12.28-phase3`)
**المرحلة الثالثة (Phase 3) — واجهة التسريعات الموحدة + نواة `war_latest_player_state` — 28 ديسمبر 2026 (`2026.12.28-phase3`)**

### قواعد التنفيذ الدائمة (مرجع إلزامي لكل المراحل القادمة)
- عند تعديل أي ميزة: فحص جميع المستدعين والخدمات وأثر الصلاحيات والحسابات وتحديث المسارات المتأثرة جميعاً.
- لكل قيمة شخصية مصدر حقيقة واحد ومكان إدخال أساسي واحد (يمكن العرض في عدة أماكن دون تكرار التخزين).
- لا يُنشأ `Service` أو `Widget` جديد إذا كان الموجود قابلاً لإعادة الاستخدام.
- لا يُعتبر توثيق التوحيد تنفيذاً فعلياً.

### ما تم تنفيذه في Phase 3
- **واجهة التسريعات الموحدة ([player_speedups_section.dart](file:///c:/Users/DELL/Desktop/انتقام جديد/lib/profile/widgets/player_speedups_section.dart)):**
  - إلغاء التبويبات الخمسة واستبدالها بمدخل واحد يضم قسمين بمؤشر سفلي أزرق ملكي دون سحب جانبي:
    1. **`التسريعات الأساسية`:** جدول موحد **`الفئة | الحرة | التدريب | العلاج`** (من اليمين لليسار) برموز زمنية `LTR` (`1M`..`24H`)، مضاعف مستقل لكل `(نوع × فئة)` يظهر أثناء التحرير فقط دون ضرب مكرر، إخفاء خلية (`—`) أو صف كامل أو عمود كامل مع تمدد المتبقي، إجمالي تحت كل عمود + إجماليات مركبة (`الحرة+التدريب`، `الحرة+العلاج`، `الكل`) دون حساب الحرة مرتين.
    2. **`الصناديق وأحجار المجد`:** صناديق الساعتين (عدد × 2س) + أحجار المجد مستقلة + فئات العلاج الخاصة المعزولة تماماً.
  - زر إعدادات واحد، زر تصفير واحد (بتأكيد دون حذف السجل أو الحفظ تلقائياً)، وزر حفظ موحد أزرق ملكي (`#1746A2`).
- **عقد `war_latest_player_state` ([20261228000005_war_latest_player_state_and_contracts.sql](file:///c:/Users/DELL/Desktop/انتقام جديد/supabase/migrations/20261228000005_war_latest_player_state_and_contracts.sql)):**
  - جدول إسقاط لأحدث حالة لاعب في الحرب يحدَّث بالـ Trigger على `war_entries` لدعم قراءة `O(300)` للمنسق، مفهرس ومؤمَّن بـ RLS وعزل المالك دون تعديل `player_castles` أو تفعيل `confirm_return_v2`.
- **التحقق:** `test/phase3_speedups_and_war_delta_test.dart` (**`6/6` ناجح** بما فيه مقاسات `320/375/390/430px` صفر Overflow).
- **المرحلة التالية:** `Phase 4` — غرفة عمليات المنسق الكاملة، الإحصائيات والتقارير الشهرية، وتكامل Supabase الحي/Staging.

---

## حالة الدفعة السابقة (`2026.12.28-phase2`)
**المرحلة الثانية (Phase 2) — العقود الذرية متعددة المعدلات وأساس معلومات وتطوير القلعة — 28 ديسمبر 2026 (`2026.12.28-phase2`)**

- **العقد الذري متعدد المعدلات (`confirm_calculation_v3`):**
  - إنشاء الهجرة الآمنة [20261228000004_confirm_calculation_v3_multi_rate.sql](file:///c:/Users/DELL/Desktop/انتقام جديد/supabase/migrations/20261228000004_confirm_calculation_v3_multi_rate.sql) (دون تعديل أي Migration تاريخية ودون تفعيل `confirm_return_v2`).
  - إضافة `AtomicMultiRateItem` و`executeAtomicMultiRateCalculation` في [calculator_cloud_operations_service.dart](file:///c:/Users/DELL/Desktop/انتقام جديد/lib/calculators/services/calculator_cloud_operations_service.dart) لتجميع الموارد والتسريعات عبر عدة معدلات في معاملة واحدة، مع فحص `inventory_revision` و`rate_version` و`idempotency_key` والأهلية الصريحة لـ `boxes2h` وفئات العلاج الإضافية.
- **أساس قسم «معلومات وتطوير القلعة» (مؤجل المحتوى تنفيذياً):**
  - توحيد عنوان المدخل والشاشة في [main_navigation_shell.dart](file:///c:/Users/DELL/Desktop/انتقام جديد/lib/main_navigation_shell.dart) و[published_tables_explorer_screen.dart](file:///c:/Users/DELL/Desktop/انتقام جديد/lib/evolution/screens/published_tables_explorer_screen.dart) مع الحفاظ على الناشرين الأربعة (`هبوب النود`, `عيوش`, `أمولة`, `ملح`) وإعادة استخدام `InternalSmartSearchService`.
  - توثيق المواصفات الكاملة في [CASTLE_INFO_AND_EVOLUTION_SPEC.md](file:///c:/Users/DELL/Desktop/انتقام جديد/docs/product/CASTLE_INFO_AND_EVOLUTION_SPEC.md).
- **التحقق:** `dart analyze` (`0` أخطاء على ملفات الإنتاج المعدلة) + `test/phase2_multi_rate_and_castle_info_test.dart` (`3/3` ناجح) + `test/fix_05_rates_and_inventory_test.dart` (`4/4` ناجح).
- **المرحلة التالية:** `Phase 3` — نواة الحرب وغرفة عمليات المنسق (300 لاعب) ومساعد المنسق.

---

## حالة الدفعة السابقة (`2026.12.28-phase1`)
**المرحلة الأولى (Phase 1) — توحيد المعمارية وإصلاحات الهوية البصرية والعقود — 28 ديسمبر 2026 (`2026.12.28-phase1`)**

- **توحيد القرارات (`DECISIONS_LOG.md`):** فك تكرار المعرفات الثمانية (`D-17`, `D-62`, `D-63`, `D-64`, `D-65`, `D-66`, `D-121`, `D-122`) مع حفظ التاريخ وتوثيق القرارات الحاكمة `P1-01` .. `P1-11` وإلغاء `D-3A-03` و`D-3B-01` (التسوية التلقائية للجيش).
- **الهوية البصرية المصححة:** توحيد زر الحفظ الرئيسي `UnifiedSaveConfirmButton` باللون الأزرق الملكي (`#1746A2`) وتحديث `UnifiedConfirmDialog`، وتلوين رأس «البيانات الأساسية» في `PlayerCastleSection` بالأخضر (`#15803D`) مع إضافة حقل **الاسم المؤقت** (`castle_temp_name_field`).
- **توحيد الترتيب والخصوصية (`P1-02`):** إزالة `valueOnly` من `LeaderboardParticipationLevel` وتحويل القيمة القديمة `value_only` تلقائياً إلى `none` دون كشف القيمة الخام أو المركز، وإصلاح `player_profile_screen.dart` لإزالة `clamp(0,3)` على تبويب `أخرى`.
- **عقود Backend الآمنة (`20261228000003_phase1_contracts_and_consolidation.sql`):**
  - تعطيل تنفيذ `confirm_return_v2` لغير المخولين (`REVOKE EXECUTE FROM PUBLIC, anon, authenticated`).
  - إصلاح `get_unified_leaderboard_scoped` لاستخدام `owner_user_id` و`canonical_value` وثلاثة مستويات فقط.
  - إصلاح `get_scoped_kingdom_leaderboard` لاستخدام `kingdom_memberships` و`kingdoms` بدل `profiles.kingdom_number`.
  - إصلاح فرادة `user_display_preferences` عند `kingdom_number IS NULL` وإضافة فهرس `idx_pfv_kingdom_feature_leaderboard`.
  - تشديد RLS بعزل `owner` على جداول `2026-12-28` وتوثيق الجداول المرجعية الرسمية (`P1-11`).
- **التحقق:** `dart analyze` (`0` أخطاء على الملفات المعدلة) + `test/player_ui_review_20261228_test.dart` (`17/17` ناجح) + اختبارا `P1-02` في `field_review_2026_12_27_test.dart` و`field_review_2026_12_27_v3_test.dart` ناجحان. (إخفاقات قديمة في نصوص `#9901` و`اسم اللاعب` موثقة لأنها تتعارض مع التوجيهات الأحدث.)
- **المرحلة التالية:** `Phase 2` — الحاسبات والمعدلات المحفوظة والاعتماد الذري متعدد المعدلات وأساس جداول التطوير.

---

## حالة الدفعة السابقة (`2026.12.27-field-review-v3`)
**حزمة التصحيحات الشاملة بعد المعاينة المباشرة — 27 ديسمبر 2026 (`2026.12.27-field-review-v3`)**

البناء المحلي الحالي `2026.12.27-field-review-v3` (استبدال `2026.12.27-field-review-v2`). تم تنفيذ التصحيحات الشاملة (البنود 01–53) دون المساس بالبيئة السحابية الحية أو تسجيل الدخول الحقيقي:
- **نظام التصميم والمضاعفات وإعدادات العرض (§02–§04):** توحيد ألوان الأرقام والوحدات والمضاعفات لتكون داكنة/سوداء (`#111827` في الفاتح) بخلفية بيضاء داخل إطار الإدخال في الطرف الأيسر دون تلوين عند الاختيار (`UnifiedQuantityField`, `MultiplierInputField`, `ArabicNumberFormatter`)، وإنشاء نظام إعدادات العرض الموحد أعلى التبويبات (`UnifiedTabDisplaySettings`) مع حفظ القوالب المسماة والبحث والتطبيق والنسخ واستعادة الافتراضي.
- **القلعة والفيلق والحشد والمسيرة (§09–§11, §15):** توحيد إعدادات تبويب القلعة في زر واحد أعلى التبويب، إضافة قائمة منبثقة لعدد الخاصيات (1–5) منفصلة عن خاصيات أنواع الجيش (0–5)، إعادة تنظيم `حجم الفيلق` في جدول مدمج واحد (فيلق وحشد × بدون سوبر/بسوبر × 25%/35%/50%) بزر حفظ واحد، وإضافة قسم `عدد المسيرة` (25%، 50%، وأنواع إضافية).
- **الموارد والصناديق والتسريعات والجيش (§12–§14, §16–§18):** وضع المباشر والحقيبة جنباً إلى جنب أفقياً، وإرجاع ملخص الموارد أسفل المدخلات، وإضافة المضاعف داخل حقول صناديق الموارد، وإظهار إجمالي فئات التسريعات بجوار أسمائها ووضع اسم المدة داخل إطار الإدخال، وتوسيع الجدول الشامل للجيش ليملأ العرض المتاح عند اختيار نوع أو نوعين مع إظهار إجماليات العام والمخزون للمذهب والمدرع.
- **تبويب أخرى (§19–§26):** إتاحة إضافة فئات للذهب والطاقة وخبرة الأمير ونقاط القيادة مع إجماليات الفئات، وتفصيل أقسام `VIP` و`SVIP` وعرض المكافئين، وتصحيح أسماء المواد (`نسر البارق` بالقاف، `قطع تطوير SS`، إزالة تكرار `جمرة اللهب`، ووضع `الماء السحري` و`دمعة البطل` و`جوهر التقوية 10/100` و`جمر اللهب/الرماد الأزرق` متجاورة)، وقصر الصناديق الاختيارية على إدخال عدد الصناديق فقط مع عرض البدائل دون جمعها.
- **الحرب والإحصائيات والترتيب والحاسبات والتطوير (§05–§08, §27–§41):** جعل واجهة الحرب ديناميكية حسب نوع الحرب والميزات المرتبطة (إخفاء الموارد/التسريعات/الجيش عند عدم ارتباطها)، وتسمية أيقونة `مسيرة الخصم` مع التحقق من الصلاحيات في طبقة البيانات، وإضافة أيقونة `السوبر والخاصيات` المرتبطة بالحرب واللاعب، وإضافة التغير النسبي (%) للإحصائيات الشخصية، وإضافة معايير الموارد (`الشامل` / `المباشر` / `الحقيبة`) في الترتيب مع منع كشف المركز ضمنياً في `valueOnly`، وضم `صناديق الساعتين` في سحب مخزون حاسبتي التدريب والعلاج، ودمج `التطوير والأبحاث وجداول المعلومات` في مدخل موحد، وتصحيح أسماء المشاهير (`هبوب النود`، `عيوش`، `أمولة`، `ملح`).

---

## حالة الدفعة السابقة (`2026.12.27-field-review-v2`)

البناء المحلي الحالي `2026.12.27-field-review-v2` (استبدال `2026.12.27-integrated-demo`). تم تنفيذ حزم التصحيح السبع بناءً على ملاحظات المعاينة الفعلية على الهاتف:
- **الحزمة 1 (الأداء والتجاوب ولوحة المفاتيح والمكونات المشتركة):** إضافة `viewport` (`device-width`, `viewport-fit=cover`) وCSS لمنع التكبير التلقائي في Safari iOS دون تعطيل التكبير اليدوي، وتفعيل التحميل الكسول لتبويبات `MainNavigationShell` (`_activatedTabs`)، وإزالة زر `تم` الزائد داخل `UnifiedQuantityField` مع إبقاء `TextField` مستقراً في شجرة DOM ووضع المضاعف في الطرف الأيسر.
- **الحزمة 2 (الرئيسية والقلعة والحماية والمعلومات):** تحديث `HomeScreen` (البحث الذكي + أزرار `آخر عمليات البحث` و`الأكثر بحثًا` مغلقة افتراضياً + بطاقة اللاعب المختصرة بالاسم و`UID` ورقم المملكة وقوة القتال مع التحديث التلقائي عبر `profileVersion`)؛ وإعادة بناء `PlayerCastleSection` بالنظام الموحد (`عنوان القسم | إعدادات | عرض/إخفاء` + `حفظ` أسفل كل قسم)، وإزالة زر `تعديل` المنفصل، وتعديل التسميات إلى `اسم اللاعب` و`رمز التحالف`، ودمج `معلومات القلعة` (الهيبة 1–10، المجد 1–70، الأمير 1–110، المارد القديم 1–350 ماكس، المارد الجديد 1–450 ماكس، الخصيات 0–5 بإجمالي من 15 وماكس، حجم الفيلق بـ 6 قيم مستقلة، الحشد والمسيرة، النسر بالنجومية 1–8 والمستوى 1–45 ماكس، دون المقام)، وفصل `درع الحماية` (إزالة 7 أيام) عن `مضاد التجسس` (7 أيام/28 يومًا/شهر) مع عداد UTC وتنبيه مستقل.
- **الحزمة 3 (الموارد والصناديق والتسريعات والجيش والحرب):** تحديث `PlayerResourcesSection` (ملخص علوي بدون `الشامل للصناديق`، بطاقات موارد منفصلة مع الإجمالي بجوار الاسم، السجل مضمناً أسفل الزر)، و`SafeUnsafeBoxesPanel` (13 فئة معتمدة جنباً إلى جنب آمن/غير آمن، وتوزيع يدوي بالكميات على مكافئ القمح 1/1/6/24 مع حساب المتبقي لحظياً)، و`PlayerSpeedupsSection` (تسمية `عدد المسيرة` دون المجد في الملخص وسجل مضمن)، و`PlayerArmySection` (18 رتبة متميزة، `عام` و`مخزون`، الجدول الشامل والتفصيلي)، وتعديل `WarOperationsHubService` و`WarRepository` لمنع تعديل بيانات الجيش والموارد والتسريعات الأساسية تلقائياً عند انتهاء الحرب.
- **الحزمة 4 (أخرى والذهب والطاقة والمواد والتحويلات):** إعادة تسمية تبويب `الفئات` إلى `أخرى` وإزالة التكرارات، وإنشاء `PlayerOthersSection` متضمناً الترتيب والإحصائيات والسجل، والذهب (قلعة + حقيبة بالفئات)، والطاقة (10/50/100)، وخبرة الأمير، ونقاط القيادة، و`VIP`/`SVIP` (`1 SVIP = 3 VIP`)، والماء السحري ودمعة البطل (`50 = 1`) وماء الحياة، والنقل والمسيرة والمكافآت، والمواد والأدوات (19 مادة)، والصناديق الاختيارية القابلة للتوسع.
- **الحزمة 5 (الترتيب والخصوصية والإحصائيات):** دعم `valueOnly` (`القيمة فقط`) إلى جانب `rankOnly` و`rankAndValue` و`none` في `UnifiedLeaderboardService` و`UnifiedLeaderboardScreen`، وإضافة قسم `المستبعدون من المشاركة`، وعرض تاريخ آخر تحديث (التاريخ فقط دون الساعة)، وتوسيع الميزات القابلة للترتيب من السجل الموحد والتعريفات الديناميكية.
- **الحزمة 6 (الحاسبات والأبطال والبطاقات):** إزالة بطاقات المعدلات الشخصية المكررة من واجهة `التطوير` في `MainNavigationShell` مع إبقاء إدارتها داخل حاسبتي التدريب والعلاج والبحث الذكي.

---

## حالة الدفعة السابقة (`2026.12.27-integrated-demo`)

البناء المحلي الحالي `2026.12.27-integrated-demo`. تم توحيد البيئة التجريبية المترابطة (`DemoDataSeedService`) وتوثيق دليل القبول لصاحب المشروع:
- **البيئة التجريبية المتكاملة ([demo_data_seed_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/core/services/demo_data_seed_service.dart)):** تضم الأدوار الخمسة (`Owner`, `Kingdom Owner`, `Coordinator`, `Assistant Coordinator`, `Player`)، ومملكة `#9901` بعدد لاعبين قابل للتعديل حتى `300` لاعب عبر `chooseDemoPlayer`، ومجموعتين (`مجموعة الهجوم (تجريبي)` و`مجموعة الدفاع (تجريبي)`)، وخصمين (`8804`, `8805`)، وحرباً نشطة (`war_demo_9901_1`)، وحرباً مؤرشفة للقراءة فقط (`war_demo_9901_archived`)، ومملكة عزل ثانية (`#9902`).
- **دليل التجربة والقبول ([DEMO_ACCEPTANCE_GUIDE.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/DEMO_ACCEPTANCE_GUIDE.md)):** دليل عملي لصاحب المشروع يشمل الروابط، التبديل بين الأدوار واللاعبين، ومسارات التجربة الكاملة لكل نظام.
- **التحقق:** `dart analyze lib/` (`0` أخطاء) + اختبارات التكامل والبيئة التجريبية (`demo_mode_without_login_test.dart`, `user_partitioned_storage_and_account_switch_test.dart`, `player_ui_final_polish_test.dart`, `packages_1_to_7_integration_test.dart`).

---

## تسليم الدفعة السابقة (`2026.12.27-war-final`)
**الوصول إلى الشكل النهائي لنظام الحرب وإصلاح ترقيم الصفحات للمنسق — 27 ديسمبر 2026**

البناء المحلي الحالي `2026.12.27-war-final`. تم استكمال الفجوات الوظيفية والبصرية لنظام الحرب وإصلاح تصفح جميع اللاعبين لدى المنسق:
- **إصلاح تكميلي لواجهة المنسق ([coordinator_players_groups_panel.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/widgets/coordinator_players_groups_panel.dart)):** إضافة ترقيم صفحات كامل (`Pagination` بـ 50 صفاً لكل صفحة مع أزرار `السابق` / `التالي` وعرض `عرض X–Y من أصل N (صفحة A من B)`) بحيث يتصفح المنسق جميع الـ 300+ لاعب مع بقاء البحث والتصفية والفرز على كامل القائمة.
- **مساحة عمل المنسق في الحرب ([war_management_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/war_management_screen.dart)):** إضافة `NavigationRail` جانبي لعرض سطح المكتب (`>= 900px`) للتنقل المباشر بين أقسام الحرب الستة (`ملخص الحرب`، `المشاركون`، `الجداول`، `المهام`، `الخصوم`، `الاستنزاف`) مع الحفاظ على `TabBarView` بدون سحب جانبي، والأرشيف للقراءة فقط.
- **واجهة اللاعب أثناء الحرب ([player_war_view.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/widgets/player_war_view.dart)):** توحيد أرقام الملخصات في `_buildInfoMini` لتكون سوداء `#111827` بوزن عادي `400` و`tabularFigures`.
- **التوثيق:** إنشاء [`WAR_UI_WIREFRAMES.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/WAR_UI_WIREFRAMES.md) لمخططات الهاتف والكمبيوتر لنظام الحرب.
- **التحقق:** `dart analyze lib/` (`0` أخطاء) + `44/44` اختباراً ناجحاً عبر الحزم الثماني (`phase2_coordinator_outside_war_test.dart`, `war_full_lifecycle_workspace_e2e_test.dart`, `war_management_screen_test.dart`, `war_consumption_settlement_test.dart`, `war_creation_and_participant_linking_test.dart`, `temporal_analysis_and_timers_phase2_test.dart`, `assistant_war_matrix_test.dart`, `fields_war_delivery_test.dart`).

---

## تسليم الدفعة السابقة (`2026.12.27-coordinator-final`)
**الإغلاق الوظيفي والبصري لواجهة المنسق وإدارة المملكة ومساعد المنسق (Vertical Slice) — 27 ديسمبر 2026**

البناء المحلي الحالي `2026.12.27-coordinator-final`. تم فحص وإغلاق واجهات المنسق وإدارة المملكة ومساعد المنسق دون تعديل الحاسبات أو جداول التطوير أو إعادة تصميم الحرب:
- **الرئيسية للمنسق والتجاوب ([coordinator_workspace_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/coordinator_workspace_screen.dart)):** إضافة بطاقات وصول مباشر لـ `الإحصائيات والمقارنة` و`الترتيب والحماية ومضاد التجسس` في شبكة الهاتف وسطح المكتب، وإزالة زر تبديل الوضع الداكن من `NavigationRail`، وتوحيد أرقام الملخص (`#111827`، وزن `400`، `tabularFigures`).
- **اللاعبون والمجموعات ([coordinator_players_groups_panel.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/widgets/coordinator_players_groups_panel.dart)):** تعميم `UnifiedDataTable` مع تثبيت عمود اللاعب (`pinFirstColumn: true`) على الهاتف والكمبيوتر، وعرض أول 50 نتيجة مصفاة لدعم 300+ لاعب بسلاسة، وإضافة عمود حالة `المشاركة` (`متاح` / `محجوب`) مع أرقام `LTR` سوداء بوزن عادي.
- **الحماية ومضاد التجسس ([kingdom_protection_ranking_panel.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/widgets/kingdom_protection_ranking_panel.dart)):** توحيد أرقام الترتيب والعد التنازلي بتوقيت `UTC` (`#111827`، وزن `400`، `tabularFigures`، `LTR`) دون الكتابة في قاعدة البيانات كل ثانية.
- **التوثيق:** إنشاء [`COORDINATOR_UI_WIREFRAMES.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/COORDINATOR_UI_WIREFRAMES.md) لمخططات الهاتف والكمبيوتر ومعايير القبول.
- **التحقق:** `dart analyze lib/` (`0` أخطاء) + اجتياز الاختبارات المستهدفة (`phase2_coordinator_outside_war_test.dart`, `phase2_share_grants_notifications_leaderboard_test.dart`, `phase5_groups_tables_opponents_war_ops_test.dart`, `dynamic_war_tables_persistence_test.dart`, `assistant_war_matrix_test.dart`, `coordinator_player_kingdom_war_visibility_test.dart`).

---

## تسليم الدفعة السابقة (`2026.12.27-calculators`)
**الإغلاق الوظيفي والبصري للحاسبات والمعدلات (Vertical Slice) — 27 ديسمبر 2026**

البناء المحلي الحالي `2026.12.27-calculators`. تم فحص وإغلاق الشرائح الرأسية للحاسبات والمعدلات الخمس:
- **معدلات التدريب والعلاج ([saved_rates_manager_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/screens/saved_rates_manager_screen.dart)):** استبدال حقل الثواني بحقول `يوم | ساعة | دقيقة | ثانية`، وإزالة القيم الافتراضية عند إنشاء معدل جديد، واستخدام `UnifiedQuantityField` للموارد وأحجار المجد، وإضافة زر نسخ المعدل، وربط التبويبين مباشرة بحاسبتي التدريب والعلاج.
- **حاسبة التدريب ([training_calculator_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/training_calculator_screen.dart)):** زر `إدارة المعدلات` للانتقال المباشر وإعادة تحميل المعدلات، وأرقام إدخال سوداء بوزن عادي `400` و`tabularFigures`، مع الحفاظ على الحساب المجمع (`MultiRatePoolSheet`) والميزانية المشتركة.
- **حاسبة العلاج ([healing_calculator_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/screens/healing_calculator_screen.dart)):** زر `إدارة معدلات العلاج` في الشريط العلوي، وتوحيد حقول `_buildSmallField` (`LTR`, `#111827`, `400`, `tabularFigures`) مع الحفاظ على الميزانية المشتركة والاعتماد الذري (`_commitHealingAtomic`).
- **حاسبة المسيرة ([march_speedup_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/screens/march_speedup_screen.dart)):** توحيد أرقام النتائج والمدخلات (`#111827`, `400`, `tabularFigures`, `LTR`) مع الحفاظ على الحساب المباشر والعكسي وسجلات المسيرة المحلية.
- **المخططات والربط:** توثيق المخططات في [`CALCULATORS_UI_WIREFRAMES.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/CALCULATORS_UI_WIREFRAMES.md)، والتحقق من البحث الذكي في `internal_smart_search_service.dart` و`home_screen.dart`.
- **التحقق:** `dart analyze lib/` (`0` أخطاء) + `35/35` اختباراً ناجحاً في الحزم المستهدفة الثماني (`training_calculator_engine_test.dart`, `training_rate_management_test.dart`, `healing_calculator_screen_test.dart`, `training_healing_cloud_atomic_test.dart`, `fix_03_04_healing_and_contract_test.dart`, `fix_05_rates_and_inventory_test.dart`, `batch4_glory_coins_and_calculators_test.dart`, `military_engines_test.dart`).

---

## تسليم الدفعة السابقة (`2026.12.27-player-final`)
**الإغلاق الوظيفي والبصري لميزات بيانات اللاعب (Vertical Slice) — 27 ديسمبر 2026**

البناء المحلي الحالي `2026.12.27-player-final`. تم فحص وإغلاق الشرائح الرأسية الخمس لبيانات اللاعب دون تعديل الحاسبات أو المعدلات أو جداول التطوير:

| الميزة (Vertical Slice) | الواجهة والإدخال | الحفظ والخدمات والتخزين | الصلاحيات والارتباطات | الحالة والفجوات |
| :--- | :--- | :--- | :--- | :--- |
| **1. القلعة** (`PlayerCastleSection`) | **منفذ ومتحقق منه:** أرقام `tabularFigures` سوداء `#111827` بوزن عادي `400`، عدم تطبيق المضاعفات على `UID` والمملكة والمستويات، استقلال الاسم المؤقت والأصلي. | **منفذ ومتحقق منه:** `LocalPlayerProfileRepository` + `CloudDataSyncService` + تحديث فوري لبطاقة `HomeScreen`. | **منفذ ومتحقق منه:** `UnifiedFeatureService` (`player_castle`)، تقييد تعديل المملكة والتحالف لـ `KingdomOwner` فقط، وحفظ `UTC` للدرع ومضاد التجسس. | لا فجوات محلية؛ RLS السحابية مؤجلة. |
| **2. الموارد والصناديق** (`PlayerResourcesSection` & `PlayerResourceChestsView`) | **منفذ ومتحقق منه:** الإعدادات أعلى، المباشر والحقيبة عبر `UnifiedDecimalField` مع `KeyboardAwareFormScope`، الإجماليات أسفل، وتبويب `صناديق الموارد`. | **منفذ ومتحقق منه:** `ResourceBoxEngine` + `PlayerProfileRepository.updateResources`، عدم تحويل الفراغ لصفر، ودعم التوزيع الجزئي للصناديق `<= 100%`. | **منفذ ومتحقق منه:** `UnifiedFeatureService` (`player_resources`)، الوصول للمنسق والحرب وفق صلاحيات المشاركة. | لا فجوات محلية؛ معادلات الحاسبات مؤجلة بقرار صاحب المشروع. |
| **3. التسريعات** (`PlayerSpeedupsSection`) | **منفذ ومتحقق منه:** ملخصات الإجماليات أعلى بأرقام سوداء عادية (`400`)، تبويبات مستقلة (الحرة/التدريب/العلاج/صناديق الساعتين/المسيرة)، وشبكة إدخال مدمجة. | **منفذ ومتحقق منه:** `saveDetailedSpeedupStock` + مزامنة `CastleSpeedupInventory` دون خلط الفئات أو فتح نافذة لكل مدة. | **منفذ ومتحقق منه:** `UnifiedFeatureService` (`player_speedups`)، إتاحة البيانات المصرح بها للتقارير والحرب. | لا فجوات محلية. |
| **4. الجيش والتدريع** (`PlayerArmySection`) | **منفذ ومتحقق منه:** تبويبات الأنواع، `UnifiedDecimalField` و`UnifiedQuantityField` للفعلي والمخزن متجاورين، مضاعفات بلون الوحدات `#476DA8` وإجماليات بوزن عادي `#111827`. | **منفذ ومتحقق منه:** الفصل بين الفعلي والمخزن (`stored_army`) والمحجوز، وقواعد النيزك والتدريع المعلق (`PendingArmorService`). | **منفذ ومتحقق منه:** `UnifiedFeatureService` (`player_troops`)، منع كشف المحجوز للمنسق دون تصريح ومنع خفض `X12` تحت المحجوز. | لا فجوات محلية. |
| **5. الحقيبة والفئات** (`PlayerProfileScreen` + `DynamicDefinitionService`) | **منفذ ومتحقق منه:** شبكة الفئات بعمودين (`player_categories_grid`) + عرض فئات المالك (`player_dynamic_categories_card`) والحقيبة الديناميكية (`dynamic_inventory_directory_card`) مع `UnifiedQuantityField` للحقول الكمية. | **منفذ ومتحقق منه:** `DynamicDefinitionService.savePlayerValues` + `DynamicInventoryRepository` بعزل كامل لكل لاعب ومملكة. | **منفذ ومتحقق منه:** ربط تلقائي مع البحث الذكي والمشاركة وجداول المملكة والحرب والإحصائيات والترتيب. | لا فجوات محلية. |
| **الأنظمة المؤجلة** | — | — | — | **مؤجل بقرار صاحب المشروع:** استيراد جداول التطوير الحقيقية، محتوى المشاهير، حاسبات التطوير، معادلات التدريب/العلاج/المسيرة، تسجيل الدخول الحقيقي، `Supabase Staging/Live`، Firebase. |

- **التحقق البرمجي:** `dart analyze lib/` (`0` أخطاء) + اختبارات الشرائح الخمس المستهدفة (`31/31` ناجحة في `player_ui_final_polish_test.dart`, `player_profile_test.dart`, `player_data_boxes_and_multipliers_phase3_test.dart`, `player_entry_lifecycle_e2e_test.dart`, `player_workspace_closure_test.dart`).
- **التحقق البصري:** تم فحص الواجهات في المتصفح على مقاسات الهاتف وتوثيقها في [`PLAYER_UI_WIREFRAMES.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/PLAYER_UI_WIREFRAMES.md)؛ الفحص اليدوي على جهاز iPhone حقيقي عبر الشبكة المحلية متروك لصاحب المشروع.

---

## تسليم الدفعة السابقة (`2026.12.27-import-spec`)

البناء المحلي الحالي `2026.12.27-import-spec`. تم تنفيذ الآتي دون تعديل الحاسبات أو المعدلات الشخصية:
- **الحزمة 1 (أقسام التطوير والمصادر والمشاهير):**
  - إضافة `OwnerInfoSourceDef` مع المصادر الأولية المعتمدة (`حبوب النور`، `عيوش`، `أمولة`، `ملك`) وإدارة الإضافة/التعديل/التعطيل في [owner_dynamic_tables_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/evolution/services/owner_dynamic_tables_service.dart) و[owner_tables_manager_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/owner/widgets/owner_tables_manager_screen.dart).
  - ربط نفس الجداول بمصدرها وظهورها في `التطوير` وصفحة `المشاهير` في [published_tables_explorer_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/evolution/screens/published_tables_explorer_screen.dart) والبحث الذكي.
  - دعم أنواع المحتوى: `textGuide`، `referenceImage`، `referenceInfo`، `evolutionCost`، `tierTransition`، `levelUnlock`، `requirementsConditions`، `ratesAndDiscounts`، و`mixed`.
- **الحزمة 2 (استيراد البيانات الدفعي):**
  - إضافة `previewImportBundle` و`commitImportBundle` داخل `OwnerDynamicTablesService` لدعم `JSON`، `CSV`، `TSV`، و`Excel XML`، مع معاينة قبل الاعتماد، وكشف التكرار عبر `SHA-256` وتعارض الأسماء، وكشف المواد غير المرتبطة والخلايا غير المؤكدة، وحفظ المستورد كـ `draft` دون تحويل الخلايا الفارغة إلى صفر.
- **الحزمة 3 (مواصفات التفريغ الخارجي لـ Google AI Studio):**
  - إنشاء [TABLE_IMPORT_SPEC.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/TABLE_IMPORT_SPEC.md) + [table_import.schema.json](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/import_templates/table_import.schema.json) + [sample_import_bundle.json](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/import_templates/sample_import_bundle.json) + [sample_import_template.csv](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/import_templates/sample_import_template.csv) + [sample_import_excel_template.xml](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/import_templates/sample_import_excel_template.xml) (موسومة كأمثلة `[تجريبي]`).
- **التحقق:** `dart analyze` (0 أخطاء، 0 تحذيرات) + [packages_1_to_7_integration_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/packages_1_to_7_integration_test.dart) (`2/2` ناجح).

---

## تسليم الدفعة السابقة (`2026.12.27-tables`)

البناء المحلي الحالي `2026.12.27-tables`. تم تنفيذ الآتي دون تعديل الحاسبات أو المعدلات الشخصية:
- **الربط الديناميكي الكامل ([dynamic_definition_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/core/services/dynamic_definition_service.dart)):** تمرير `usageModes` و`compatibleWarTypes` في `toUnifiedSpec()` ليظهر كل حقل ديناميكي مؤهل تلقائياً في جداول الحرب (`tableColumnFeaturesForWar`) وجداول المملكة والمشاركة والإحصائيات والمقارنة والترتيب.
- **نظام الجداول الموحد ([owner_dynamic_tables_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/evolution/services/owner_dynamic_tables_service.dart)):**
  - دعم 7 أنواع جداول (`referenceInfo`, `evolutionCost`, `tierTransition`, `levelUnlock`, `requirementsConditions`, `ratesAndDiscounts`, `mixed`)، وحالات (`draft`, `published`, `disabled`)، وحفظ الإصدارات السابقة (`previousVersions`) عند تعديل الجداول القابلة للحساب.
  - أعمدة بمفاتيح ثابتة (`columnKey`) تدعم 11 نوع بيانات وأدوار الحساب المستقبلية وربط الحقيبة وحقول اللاعب، وصفوف تدعم القيم المفقودة (`null`) والصفر الصريح (`0`) واللصق الجدولي (`parseTabularPaste`) والخصومات المشروطة المنفصلة (`OwnerTableDiscountDef`).
- **واجهات المالك واللاعب:**
  - [owner_tables_manager_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/owner/widgets/owner_tables_manager_screen.dart) (مربوطة في [owner_definitions_manager_tab.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/owner/widgets/owner_definitions_manager_tab.dart)) لإنشاء الجداول وتعديلها ونسخها ومعاينتها ونشرها وإضافة الأعمدة والصفوف والخصومات والأمثلة التجريبية (`[تجريبي]`).
  - [published_tables_explorer_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/evolution/screens/published_tables_explorer_screen.dart) (مربوطة في تبويب التطوير [main_navigation_shell.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/main_navigation_shell.dart) والبحث الذكي [internal_smart_search_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/core/services/internal_smart_search_service.dart)) لعرض الجداول المنشورة فقط عبر `UnifiedDataTable` دون أزرار حاسبة للجداول المرجعية.
- **التحقق:** `dart analyze` (0 أخطاء، 0 تحذيرات) + [owner_tables_and_linking_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/owner_tables_and_linking_test.dart) (`2/2` ناجح).

---

## تسليم الدفعة السابقة (`2026.12.27-owner-ko`)

البناء المحلي الحالي `2026.12.27-owner-ko`. تم تنفيذ الآتي دون تعديل الحاسبات أو المعدلات أو جداول التطوير:
- **نظام التعريفات الديناميكية ([dynamic_definition_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/core/services/dynamic_definition_service.dart)):** إدارة الفئات (`DynamicCategoryDef`) والحقول (`DynamicFieldDef` بـ 11 نوع بيانات) وربطها تلقائياً بـ `UnifiedFeatureService.registerDynamicSpec`، وحفظ قيم كل لاعب ومملكة بمعزل تام.
- **واجهة المالك ([owner_dashboard_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/owner/screens/owner_dashboard_screen.dart) و[owner_definitions_manager_tab.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/owner/widgets/owner_definitions_manager_tab.dart)):** إضافة تبويب `الفئات والحقول والحقيبة` لإنشاء/تعديل/تعطيل الفئات والحقول ونشر عناصر الحقيبة (`DynamicInventoryRepository`) مع الحفاظ على عزل المالك.
- **واجهة اللاعب ([player_profile_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/screens/player_profile_screen.dart)):** عرض فئات المالك تلقائياً في `بياناتي ← الفئات` وفتح نموذج موحد الإدخال (`UnifiedQuantityField` للمدخلات الكمية) يحفظ لكل لاعب ومملكة ويزامن مع `UnifiedFeatureService`.
- **جداول المنسق ([kingdom_stats_tables_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/kingdom_stats_tables_screen.dart)):** ظهور الحقول الديناميكية المؤهلة (`usableInTables`) تلقائياً مع احترام المشاركة وسحبها (`محجوب`).
- **قائد المملكة ([kingdom_owner_dashboard_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/kingdom/screens/kingdom_owner_dashboard_screen.dart)):** دعم تعدد قادة المملكة في إعدادات المملكة مع حفظ سجل التدقيق.
- **المتبقي:** اختبار التكامل الحي على `Supabase Staging` (5 أدوار/مملكتان)، ومراجعة تفاصيل الحاسبات والمعدلات وجداول التطوير في دفعة مستقلة بعد وصول مواصفات المالك.

---

## تسليم الدفعة السابقة (`2026.12.27-three-packages`)

البناء المحلي الحالي `2026.12.27-three-packages`. تم استكمال الفجوات المتبقية فوق تسليم Codex (`2026.12.27-fields-war`) دون تعديل الحاسبات أو المعدلات أو جداول التطوير:
- **حزمة بيانات اللاعب:** إضافة مداخل ونوافذ متخصصة موحدة الإدخال (`UnifiedQuantityField`) لفئات **السمات (0–5)**، **الحشود والتعزيزات والخوارق**، و**الطاقة والخبرة** في [player_profile_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/screens/player_profile_screen.dart) مع الحفظ دون مسح الحقول غير المعدلة.
- **حزمة المملكة والمنسق:** توسيع المشاركة والصلاحيات عبر `_service.allSpecs` في [unified_feature_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/features/services/unified_feature_service.dart) و[permission_center_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/features/screens/permission_center_screen.dart)، ودعم الأعمدة غير الرقمية (`text`, `boolean`, `enumType`, `timer`) وملخصاتها (`متاح: N`) في [kingdom_stats_tables_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/kingdom_stats_tables_screen.dart).
- **حزمة الحرب:** إصلاح شريط إرشاد المرحلة للحرب المؤرشفة (`الأرشيف (للقراءة فقط)`) وتباين الألوان في [war_overview_tab_part.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/parts/war_overview_tab_part.dart)، وتعريب مفاتيح الرتب القديمة (`tier10` ← `عادي 10` إلخ) في شاشة تأكيد التسوية [war_actions_panel.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/widgets/war_actions_panel.dart).
- **التحقق:** `dart analyze` (0 أخطاء، 0 تحذيرات) + `test/three_packages_closure_test.dart` (3/3 ناجح).

---

## تسليم Codex السابق (`2026.12.27-fields-war`)

البناء المحلي الحالي `2026.12.27-fields-war`. بُني مرة واحدة، استجاب localhost و192.168.1.6 على 8899 بحالة 200 وتطابق ملف main.dart.js في الرابطين مع SHA-256 المحلي `4F89AEE6454F4F5225BDAE2F46ED97B066F9DFB9239CCE660FEE85C03BB086CA`.

تحقق إضافي بعد البناء في ملف Chrome معزول بمحاكاة 360 و390 و430 بكسل. ظهرت أرقام الموارد كاملة و440,000 مشاة، وفُتحت الطاقة والخبرة. بعد مشاركة القمح المباشر أنشأ المنسق جدولًا للاعبين أظهر 12,000,000 للأول وشرطة للثاني وإجمالي 12,000,000. في الحرب المزروعة ظهرت مهمة للاعب، ثم أُغلقت الحرب وأكد اللاعبون الثلاثة العودة دون تغيير الأعداد، وظهرت 3 من 3 للمنسق. أُرشف السجل واستعيد بعد إعادة التحميل. ما زال شريط الإرشاد يعرض مرحلة التجهيز في الأرشيف، وبعض العناوين مقتطعة والرتب القديمة تظهر بمفاتيحها في التسوية. أرسلت أداة إدخال الاختبار نص الهدف العربي بعلامات استفهام، فيلزم التحقق من إدخال نص المهمة يدويًا. لم تُختبر دورة حرب جديدة بالكامل ولا جهاز فعلي.

نجح اختبار إضافي لعزل الإذن بين المباشر والحقيبة ومنع تسوية مراجعة قديمة، ليصبح المجموع 10 اختبارات مختلفة.

الأولوية الحالية للحزم الثلاث أدناه. لا تعديل للحاسبات والمعدلات وقواعد الخصم أو جداول التطوير أو المالك أو Live. مسارات التجربة المحلية تعمل في المتصفح والعنوان نفسيهما. لا اعتماد نهائي.

| الحزمة | الحالة | ما تم ربطه | العمل المتبقي |
|---|---|---|---|
| اللاعب | PARTIALLY_VERIFIED | فتح مجموعات الكتالوج من الفئات، إدخال موحد للكميات في الكتالوج والحقيبة الديناميكية، تخطيط موارد ضيق، قراءة الرتب القديمة وحفظها دون مضاعفة، فصل المذهب والمدرع المخزنين عن الفعلي في stored_army | استكمال المداخل المتخصصة للسمات والخوارق ومحتوى الفئات غير المعرّف، تعميم الإدخالات، مراجعة بقية مقاسات الهاتف والسجل |
| المملكة والمنسق | PARTIALLY_VERIFIED | أذونات مستقلة للقوة ومستوى القلعة والمباشر والحقيبة لسبعة موارد. تعديل الاختيار يسحب المنح المحذوفة. جداول من البيانات المصرح بها داخل الحرب وخارجها مع اختيار أعضاء ومجموعات وترتيب الأعمدة وتعديلها ونسخ القالب والتصفية والفرز والإجماليات. القالب يحفظ المعرفات دون أرصدة. | التعميم على الأنواع غير الرقمية وبقية الحقول، اختبار جميع مسارات الطلبات والتفويض والترتيب. اختيار المجموعة يثبت قائمة أعضائها وقت الاختيار. |
| الحرب | IN_PROGRESS | تسجيل تقديرات الخصم وتاريخها ومصدرها ومجموعة البحث على سجل الرادار، مهام ومحاولات يصرح اللاعب بنتيجتها، نطاقات التحليل الزمني، إغلاق ومراجعة الجيش الحالي حسب الرتبة وحماية الحجز والتحديث الأحدث، أرشيف للقراءة بعد تأكيد الداخليين | ربط جداول الخصم القديمة بهوية الرادار، تفصيل أسباب الاستنزاف، اكتمال التخصيص والمرشحين، اختبارات فشل الكتابة والتعافي، اختبار الدورة بكل الحسابات. التسوية يدوية لتأكيد الجيش الموجود وتعديل الرتب الموجودة، ولا تستنتج خسائر أو تعدّل الموارد تلقائياً. ليست معاملة قاعدة بيانات ذرية. |

فحص ما قبل البناء في Chrome بعرض الهاتف شمل القلعة والفئات والموارد والتسريعات والجيش. عولج قطع الأرقام في الموارد وظهور الرتب القديمة فارغة. نجحت 9 اختبارات مستهدفة في fields_war_delivery_test وdemo_roster_march_test وfix_06_context_and_settlement_test. تحليل Dart خال من الأخطاء والتحذيرات وبقيت ملاحظتا تنسيق في اختبارات FIX_02 وFIX_03_04 السابقة.

## البناء السابق
**دفعة 27 ديسمبر 2026 — المملكة المحلية ومسيرات الخصوم**

نجح بناء Web التجريبي `2026.12.27-roster-marches` مرة واحدة. استجاب localhost و192.168.1.6 على المنفذ 8899 بحالة 200 وتطابق SHA-256 لملف main.dart.js مع البناء المحلي `3BB1A6E611847FFFB9452D779385392459E85833BF6B973F61FEC8A516A16448`. التجربة محلية في المتصفح نفسه وبالعنوان نفسه. لا توجد مزامنة بين الهاتف والكمبيوتر. لا قبول نهائي لهذه الدفعة.

شمل فحص Chrome عروض 360 و390 و430 بكسل. تم اختيار فارس الصحراء ومشاركة القوة وظهورها للمنسق 52,100,000 بعد إعادة التحميل. بدأ رادار الخصم 8804 بمدة 300 ثانية وأضيفت 60 ثانية ثم استعيد العداد وسجل العمليتين بعد إعادة التحميل مع بقاء وقت البداية. بقي اقتطاع عنوان المنسق على الهاتف وبعض عناوين الحرب. لم يُختبر هاتف فعلي. تحليل Dart دون أخطاء أو تحذيرات مع ملاحظتي تنسيق في اختباري FIX_02 وFIX_03_04.

| الحزمة | الحالة | التنفيذ وما تبقى |
|---|---|---|
| A | IN_PROGRESS | بقيت إصلاحات المرحلة السابقة. تمييز صفر القوة عن المفقود للإدخال الجديد. لم يُحسم الاعتماد الذري لعدة معدلات وتطابق المخزون والتطوير. |
| B | IN_PROGRESS | توسعة مضاعفات UnifiedQuantityField وإزالة تقريب العرض إلى أربع خانات أثناء التحرير وإضافة تم. إظهار جيش البداية ونسبة المشاركة وإلغاء أرقام الميزانية المفترضة. بقي تعميم الحقول والتحقق من كل المقاسات. |
| C | PARTIALLY_VERIFIED | 3 لاعبين افتراضيًا وحتى 300، إنشاء الملف عند أول فتح، الاحتفاظ بالملفات عند خفض العدد، تبديل الهوية وإعادة بناء الواجهة، قائمة المنسق ومشاركة القوة للقراءة وسحبها. بقيت بقية الحقول والقوالب والتحقق من التفويض الفعلي. |
| D | IN_PROGRESS | اختيار المشاركين من المملكة وتصفية حروب اللاعب في شاشة الإدارة. ربط الرادار والاختيار السريع وتبويب الخصوم بسجل WarOpponentKingdom. مدة مخصصة وتعديل بالثواني مع حفظ البداية وسجل التعديلات والبحث والترتيب. انتهاء العداد ينتظر تأكيدًا. بقي إكمال تقديرات الخصوم والمهام والاستنزاف والتسوية والأرشيف. |
| E | NOT_STARTED | لا إضافات جديدة لإدارة المالك وقائد المملكة في هذه الدفعة. تظل شاشات المرحلة السابقة متاحة. |
| F | IN_PROGRESS | ربط هوية اللاعب بالمملكة والمشاركين. رحلة إنشاء جدول ثم حرب وإغلاقها واستعادة الأرشيف لم تُختبر من البداية للنهاية. |

نجحت 9 اختبارات محددة في demo_roster_march_test.dart وdemo_mode_without_login_test.dart بعد تصحيح عرض مفاتيح التفويض. تشمل اختبارات الخدمة صفر القوة ومشاركة المنسق وسحبها واستعادة الإذن، عزل الهويات واستعادة نموذج المسيرة. أضيفت تصفية شاشة الحروب بعد الاختبار. لا اعتماد سحابي ولا نشر. لا تغيير لقواعد الإلغاء والاسترداد أو تكاليف اللعبة غير المحسومة.

## تسليم المرحلة السابقة
- **Current Major Phase:** المرحلة الكبرى الثانية — واجهة المنسق خارج الحرب (`Coordinator Outside War`)
- **Current Session:** مكتملة (`IMPLEMENTED` / `VERIFIED` بالاختبار المستهدف) — مع استكمال الفجوات المتبقية من المرحلة الأولى، بانتظار التجربة اليدوية والاعتماد على المنفذ `8899` قبل الانتقال إلى المرحلة الكبرى الثالثة (واجهة المنسق أثناء الحرب وإدارة الحروب)
- **Build Tag:** `2026.12.27-phase2`
- **Review State:** [`docs/product/EXECUTION_STATE.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/EXECUTION_STATE.md) (`IMPLEMENTED`, بانتظار القبول اليدوي)

---

## ملخص المرحلة الكبرى الثانية (واجهة المنسق خارج الحرب)
- **استكمال المرحلة الأولى:**
  - إضافة مداخل مستقلة لـ `معدلات التدريب المحفوظة` و`معدلات العلاج المحفوظة` في تبويب التطوير (`lib/main_navigation_shell.dart`) والبحث الذكي (`SavedRatesManagerScreen`).
  - ربط `EvolutionCalculatorScreen` بـ `LocalPlayerProfileRepository` و`DynamicInventoryRepository` عبر زر `سحب من القلعة والحقيبة` وإزالة Placeholder الرقمي (`مثال: 5000`).
- **واجهة المنسق خارج الحرب (`CoordinatorWorkspaceScreen`):**
  - **الملخص والقيادة:** إضافة مؤشرات اللاعبين والمجموعات والطلبات النشطة في الرئيسية مع الوصول السريع للجداول المخصصة (`KingdomStatsTablesScreen`) والتحليلات.
  - **إدارة اللاعبين والمجموعات (`CoordinatorPlayersGroupsPanel`):** دعم 300+ لاعب، البحث بالاسم/UID، الفرز والتصفية بالمجموعة، إنشاء/تعديل/حذف المجموعات دون تكرار بيانات اللاعب، وفتح بيانات اللاعب المصرح بها فقط.
  - **الإحصائيات والترتيب والمقارنة (`CoordinatorAnalyticsComparePanel`):** نطاقات (المملكة / مقارنة مجموعات / مقارنة لاعبين)، اختيار الميزة والفترة، التغير العددي والنسبي، وتمييز المؤكد والمفقود دون تحويل الغياب إلى صفر.
  - **متابعة الدرع ومضاد التجسس (`KingdomProtectionRankingPanel`):** عد تنازلي مباشر في الواجهة كل ثانية دون كتابة في قاعدة البيانات، مع البحث والتصفية بالمجموعة.
  - **تفويض مساعد المنسق (`_buildAssistantsPermissionsTab`):** تفعيل/سحب الصلاحيات السبع (`AssistantPermission`) للمنسق/قائد المملكة فقط مع منع التفويض الذاتي.

---

## حالة حزمة الإصلاحات (FIX_01 → FIX_06 & UI)
| البند | النطاق | الحالة | التحقق المنفذ |
| :--- | :--- | :---: | :--- |
| **FIX_01** | `G3 & G2`: سلامة بيانات القلعة (عدم قص `princeLevel=85` عند تعديل الاسم) وحفظ حضور القيم (`presence`) في سجل الموارد | `VERIFIED` | `test/fix_01_data_integrity_regression_test.dart` (5/5) |
| **FIX_02** | `G1 & Q1`: التدريع المعلق الذري المستدام، التحقق من النيزك قبل البدء، منع خفض `خارق 12` تحت المحجوز، التراجع عند فشل التخزين، عزل المستخدم/المملكة | `VERIFIED` | `test/fix_02_armor_conversion_test.dart` + `player_workspace_closure_test.dart` + `phase4_mobile_input_snapshots_armor_test.dart` (16/16) |
| **FIX_03** | `C1 & B2`: تصحيح قراءة `speedupSeconds` في حاسبة العلاج (`100 × 60 = 6000ث / 100د`)، خصم عملات المجد، عزل حزم التسريع (`healing`/`universal` فقط)، واستدامة `idempotencyKey` مع التراجع عند الفشل | `VERIFIED` | `test/fix_03_04_healing_and_contract_test.dart` (3/3) |
| **FIX_04** | `C2 & B1`: مطابقة عقد `confirm_calculation_v2` (توليد UUID v4، تمرير `inventoryRevision` رقمي متزايد، التحقق من UUID المعدل، رفض المعاينة المتقادمة) | `VERIFIED` | `test/fix_03_04_healing_and_contract_test.dart` (3/3) |
| **FIX_05** | `C3 & G4`: شاشة مستقلة لإدارة المعدلات (`SavedRatesManagerScreen`) ومداخل بحث منفصلة للمعدلات والحاسبات، مستودع الحقيبة الديناميكية (`DynamicInventoryRepository`) وربطه بالبحث ودليل البيانات، وتوضيح التوزيع الجزئي للصناديق (`<= 100%`) | `VERIFIED` | `test/fix_05_rates_and_inventory_test.dart` (4/4) |
| **FIX_06** | `I1 & I2`: تمرير سياق الميزة (`initialFeatureKey` / `initialFieldKey`) لشاشات الترتيب والتطور، إظهار الصفر الصريح، ربط `get_unified_leaderboard_scoped`، والتراجع الذري عند فشل حفظ سجل تسوية الحرب | `VERIFIED` | `test/fix_06_context_and_settlement_test.dart` (3/3) |
| **UI (U1/U2/C4)** | إخفاء قسم المشاهير الفارغ عن اللاعب، وإصلاح تباين شرائح الخصم والنصوص في `EvolutionCalculatorScreen` وإصلاح Overflow في شاشات العلاج والترتيب | `VERIFIED` | `dart analyze` + اختبارات الواجهة أعلاه |

---

## خريطة المراحل الكبرى (Major Phases Roadmap)
1. **المرحلة الكبرى الأولى (الحالية):** إغلاق واجهة اللاعب عبر 5 جلسات مترابطة (`Session 1` → `Session 5`).
2. **المرحلة الكبرى الثانية (مؤجلة حتى اعتماد واجهة اللاعب):** واجهة المنسق خارج الحرب.
3. **المرحلة الكبرى الثالثة (مؤجلة):** واجهة المنسق أثناء الحرب وإدارة الحروب.
4. **المرحلة الكبرى الرابعة (مؤجلة):** استكمال بقية الأدوار والتكامل والأمان وتسجيل الدخول والربط السحابي النهائي.

---

## خريطة الجلسات الخمس لإغلاق واجهة اللاعب
| الجلسة | النطاق | المعرفات المستهدفة | الاعتمادية |
| :--- | :--- | :--- | :--- |
| **Session 1** | المعمارية ومصادر الحقيقة + نظام التصميم وتجربة المستخدم (Compact UI & Mobile-First) | `PW-ARCH-01..04`, `PW-DS-01..06`, `PW-NAV-01` | نقطة البداية |
| **Session 2** | الرئيسية والبحث + دليل بياناتي + القلعة + الدرع + الموارد والصناديق + التسريعات + المسيرة والعملات + الجيش وتحويل المدرع + الحقيبة الديناميكية | `PW-HOME-01`, `PW-CAS-01`, `PW-SHD-01`, `PW-RES-01`, `PW-BOX-01`, `PW-SPD-01`, `PW-MRC-01`, `PW-ARM-01`, `PW-TRN-02`, `PW-INV-01` | Session 1 |
| **Session 3** | المعدلات والحاسبات (التدريب، العلاج، المسيرة، الاعتماد الذري `confirm_calculation_v2`) + التطوير والجداول والكتالوج المرجعي والمشاهير والكاش | `PW-RAT-01`, `PW-TRN-01`, `PW-HEL-01`, `PW-MRC-02`, `PW-CALC-01`, `PW-EVO-01..03`, `PW-REF-01` | Session 2 |
| **Session 4** | الصلاحيات والترتيب والسجل والإحصائيات + واجهة حرب اللاعب وتكامل بيانات المنسق (300 لاعب، التخصيص، التحديث المستمر، الإغلاق الذري) | `PW-PRM-01..03`, `PW-WAR-01..05`, `PW-CRD-01` | Sessions 1–3 |
| **Session 5** | Backend وقاعدة البيانات (`20261227000002` / RLS / PGlite) + الاختبارات النهائية الشاملة + تجربة المتصفح (لاعب + منسق) + فحص الأسرار + Commit/Push + تشغيل LAN | `PW-BE-01..03`, `PW-QA-01` | Sessions 1–4 |

---

## Completed Requirements
* **Session 1 (`PW-ARCH-01..03`, `PW-DS-01..06`, `PW-NAV-01`):**
  * تثبيت مرجع المتطلبات التفصيلي في `docs/PLAYER_WORKSPACE_REQUIREMENTS.md` وخريطة المراحل الأربع الكبرى وحالة التنفيذ في `docs/product/EXECUTION_STATE.md`.
  * مراجعة الخدمات الـ 12 والتكرارات الـ 7 وتأكيد مصادر الحقيقة دون إنشاء خدمات موازية (`ResourceMultiplierOption` موحد في `lib/core/resource_multiplier_option.dart`، جميع `TabBarView` تستخدم `NeverScrollableScrollPhysics`، وتوافق ترتيب الموارد/الجيش/التسريعات).
  * ترقية `UnifiedQuantityField` (`lib/core/widgets/unified_arabic_number.dart`) و`UnifiedNumericField` (`lib/core/widgets/unified_form_fields.dart`) لدعم `Next/Done ✓` (`onNext` / `onDone`)، عرض الرقم LTR يساراً والوحدة العربية (`#476DA8`) يميناً داخل نفس الحقل المضغوط (`32px`)، والتمييز الصارم `Null != 0`.
  * إزالة Placeholder الرقمي (`hintText: 'مثال: 15000'`) من `player_resource_chests_view.dart`، وتوحيد ألوان `ChoiceChip` في `player_castle_section.dart`, `player_resources_section.dart`, `player_resource_chests_view.dart`, `player_speedups_section.dart` عبر `context.appColors.primarySoft` و`textPrimary` لدعم الوضعين الفاتح والداكن.

* **Session 2 (`PW-HOME-01`, `PW-CAS-01`, `PW-SHD-01`, `PW-RES-01`, `PW-BOX-01`, `PW-SPD-01`, `PW-MRC-01`, `PW-ARM-01`, `PW-TRN-02`, `PW-INV-01`):**
  * **تحويل المدرع الذري (`PW-TRN-02`):** ترقية `PendingArmorService` (`lib/profile/services/pending_armor_service.dart`) لدعم الحفظ المحلي المعزول عبر `StorageScopeResolver`، وحجز `خارق 12` (`reservedUnitsFor`) لمنع التحويلات المتعارضة، ومفاتيح `Idempotency`؛ وربط `PlayerArmySection` بالتدفق الثنائي المعتمد (بدء التدريع المعلق يخصم النيزك مرة واحدة ويحجز خارق 12 دون تعديل الفعلي، ثم «تأكيد الاكتمال» يخصم خارق 12 ويضيف المدرع دون خصم النيزك ثانيةً).
  * **ربط مخزون المسيرة (`PW-MRC-01`):** ربط `MarchSpeedupScreen` تلقائياً بمخزون `marchSpeedup50` و`marchSpeedup25` من `LocalPlayerProfileRepository().getDetailedSpeedupStock()` عند الفتح من الرئيسية أو الحاسبات.
  * **توضيح مسار نتائج البحث (`PW-HOME-01`):** إضافة `displayPath` في `InternalSmartSearchService` وعرضه في نتائج البحث في `HomeScreen`.
  * **التحقق من اكتمال البقية:** تأكيد خلو المسار الفعلي من `summary_pool` ومن `99,999` في التسريعات ومن كلمة `Power` في الواجهة العربية.
* **Session 3 (`PW-RAT-01`, `PW-TRN-01`, `PW-HEL-01`, `PW-MRC-02`, `PW-CALC-01`, `PW-EVO-01..03`, `PW-REF-01`):**
  * إضافة نافذة معاينة الخصم قبل الاعتماد وتمرير `inventoryRevision`, `rateId`, `rateVersionUtc` في `TrainingCalculatorScreen` و`HealingCalculatorScreen`.
  * إضافة فحص تطابق `inventoryRevision` في المسار المحلي لـ `CalculatorCloudOperationsService.executeAtomicTrainingOrHealing`.
  * التحقق من 40/40 اختباراً ناجحاً و`dart analyze` (0 issues).

* **Session 4 (`PW-PRM-01..03`, `PW-WAR-01..05`, `PW-CRD-01`):**
  * التحقق من اكتمال `UnifiedLeaderboardService` (`rankOnly`), `PlayerWarView` (تأكيد عدم التغير، إزالة `army_lost` اليدوي)، `WarTemporalAnalyticsEngine` (فصل العينات بـ `fieldKey`)، و`UnifiedDataTable` لـ 300 لاعب باجتياز 81/81 اختباراً.

* **Session 5 (`PW-BE-01..03`, `PW-QA-01`):**
  * مراجعة الترحيلات `20261227000002`–`20261227000004`، وإصلاح `PendingArmorService._persist()` لنجاح اختبارات الوحدة النقية، وإعداد `SESSION_05.md` و`FINAL_EXECUTION_REPORT.md`.

## Remaining Requirements
* **بانتظار اعتماد المالك قبل المرحلة الكبرى الثانية:** مراجعة واجهة اللاعب بصرياً على الهاتف، وحسم البيانات المرجعية الناقصة (`PW-REF-01`).

## Modified Files (Session 2)
* `lib/profile/services/pending_armor_service.dart`
* `lib/profile/widgets/player_army_section.dart`
* `lib/calculators/screens/march_speedup_screen.dart`
* `lib/core/services/internal_smart_search_service.dart`
* `lib/home_screen.dart`
* `test/player_workspace_closure_test.dart`
* `docs/product/EXECUTION_STATE.md`
* `docs/product/reviews/REVIEW_STATE.md`
* `docs/product/reviews/SESSION_02.md`

## Verification Results (Session 2)
* `dart analyze`: `No issues found!`
* `flutter test` (الاختبارات المتأثرة بالجلسة 2): `44/44` ناجح (`player_workspace_closure_test.dart`, `player_profile_test.dart`, `player_data_boxes_and_multipliers_phase3_test.dart`, `speedup_consumption_ui_test.dart`, `batch4_glory_coins_and_calculators_test.dart`, `phase2_closure_verification_test.dart`, `group2_roles_and_fixes_test.dart`).
* `node scripts/secret_scan.mjs`: ناجح.

---

## Modified Files (Session 1)
* `docs/product/EXECUTION_STATE.md`
* `docs/PLAYER_WORKSPACE_REQUIREMENTS.md`
* `lib/core/widgets/unified_arabic_number.dart`
* `lib/core/widgets/unified_form_fields.dart`
* `lib/profile/widgets/player_castle_section.dart`
* `lib/profile/widgets/player_resources_section.dart`
* `lib/profile/widgets/player_resource_chests_view.dart`
* `lib/profile/widgets/player_speedups_section.dart`
* `test/session1_design_system_components_test.dart`

## Architecture Decisions (Consolidated in Session 1)
* **أولوية التخطيط في الموارد والجيش والتسريعات (معتمد لهذه المهمة):**
  * **الموارد:** الإعدادات أعلى، الإدخالات وسط، الإجماليات أسفل.
  * **الجيش:** الإعدادات أعلى، الإدخالات وسط، الإجماليات أسفل.
  * **التسريعات:** ملخصات الفئات أعلى، الإدخالات وسط، السجل والصلاحيات أسفل.
* **أولوية مصادر الحقيقة:** `DECISIONS_LOG.md` > `AI_RULES.md` > `PROJECT_SPEC.md` > `ARCHITECTURE.md` > `docs/PLAYER_WORKSPACE_REQUIREMENTS.md` > الكود الفعلي.
* **سياسة التعديل:** Replace, Connect, Consolidate — Not Overlay. لا يُنشأ `_v2` أو خدمات موازية. لا يُعدّل `AI_RULES.md` دون إذن صريح.

## Verification Results (Session 1)
* `dart analyze`: `No issues found!`
* `flutter test` (الاختبارات الانتقائية المتأثرة): `39/39` ناجح (`player_workspace_closure_test.dart`, `phase1_theme_and_tabs_verification_test.dart`, `ui_arabic_localization_test.dart`, `group1_final_ux_test.dart`, `phase6_rls_assistant_decimal_responsive_test.dart`) + `3/3` في `test/session1_design_system_components_test.dart`.
* `flutter build web --release --no-tree-shake-icons --dart-define=DEMO_MODE=true --dart-define=APP_BUILD_TAG=2026.12.27-s1 --no-web-resources-cdn --no-wasm-dry-run`: نجح (`√ Built build\web`).
* `node scripts/secret_scan.mjs`: ناجح.
* **ملاحظة المتصفح:** لم تتوفر أداة `chrome_devtools` MCP في هذه الجلسة، لذا لم يُنفذ فحص المتصفح الآلي أو اختبار هاتف iPhone فعلي. الخادم المحلي يعمل على `0.0.0.0:8095`.

## Known Blockers
1. **بيانات مرجعية بانتظار المالك (`PW-REF-01`):** قاعدة التقريب في حاسبة التطوير، جداول الأبطال/البطاقات/الأسلحة الكاملة، قواعد تحويل المذهب، وتكلفة التسريع التلقائي لتحويل المدرع.
2. **اختبار هاتف iPhone فعلي:** محاكاة مقاسات المتصفح (`320/360/390/430px`) لا تغني عن التحقق على جهاز iPhone حقيقي.

---

## Next Session
* **Next Session:** `Session 5` (المرحلة الثامنة: مراجعة Backend/RLS/Migrations واختبار SQL المعزول والقبول النهائي)
* **Next Session Entry Point:**
  1. اقرأ `docs/product/EXECUTION_STATE.md` و`docs/product/reviews/REVIEW_STATE.md`.
  2. اقرأ قسم `Session 3` في `docs/PLAYER_WORKSPACE_REQUIREMENTS.md`.
  3. استدعِ المهارات: `flutter-architecture-and-state`, `data-tables-and-custom-templates`, `ui-ux-design-system`, `testing-and-quality-gates`.
  4. راجع `CalculatorCloudOperationsService` (`confirm_calculation_v2`)، `TrainingCalculatorScreen`، `HealingCalculatorScreen`، `EvolutionCalculatorScreen`، و`UnifiedReferenceCatalogRepository`.
