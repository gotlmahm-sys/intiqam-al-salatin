# EXECUTION_STATE.md — حالة التنفيذ المركزية وتسليم الجلسات

> **المشروع:** انتقام السلاطين – انتقام جديد (`intiqam_flutter`)  
> **المرجع المركزي للمنتج وتجربة المستخدم:** [`docs/product/INTIQAM_PRODUCT_MASTER_SPEC.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/INTIQAM_PRODUCT_MASTER_SPEC.md) (الأقسام 1–16؛ تتقدم عليه القرارات الصريحة الأحدث في `DECISIONS_LOG.md`).  
> **القاعدة الحاكمة:** مشروع «انتقام جديد» فقط — لا تخلط مع Legendary، لا تمس Supabase Live، لا تفعّل تسجيل الدخول الحقيقي الآن.  
> **بروتوكول الجلسة الجديدة:** عند كتابة `نفّذ الجلسة التالية`، اقرأ هذا الملف أولاً، ثم اقرأ متطلبات الجلسة المحددة فقط في [`docs/PLAYER_WORKSPACE_REQUIREMENTS.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/PLAYER_WORKSPACE_REQUIREMENTS.md)، واستدعِ المهارات المرتبطة بها فقط من `.agents/skills/`، ثم نفّذ وحدّث هذا الملف وتوقف عند نهاية الجلسة.

---

## الحالة الحالية (Current Status)
- **Current Major Phase:** المرحلة الكبرى الأولى — إغلاق واجهة اللاعب (`Player Workspace Closure`, 5 Sessions)
- **Current Session:** الجلسة 5 (مكتملة) — اكتمال **المرحلة الكبرى الأولى (إغلاق واجهة اللاعب)** بانتظار المراجعة المستقلة واعتماد المالك
- **Last Verified Commit:** `fe2be52` (سيُحدّث بعد Commit الجلسة 5 والتقرير النهائي)
- **Build Tag:** `2026.12.27-final`
- **Review State:** [`docs/product/reviews/REVIEW_STATE.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/reviews/REVIEW_STATE.md) (`PENDING_INDEPENDENT_REVIEW`)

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
