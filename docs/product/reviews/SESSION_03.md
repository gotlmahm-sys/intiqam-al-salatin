# SESSION_03.md — تقرير الجلسة الثالثة (المعدلات والحاسبات + التطوير والكتالوج المرجعي)

## 1. تعريف الجلسة
- **رقم الجلسة:** `Session 3`
- **اسم الجلسة:** المعدلات والحاسبات + التطوير والجداول والكتالوج المرجعي والمشاهير والكاش
- **المرحلة المرتبطة بها:** المرحلة الرابعة والخامسة من الخطة الشاملة (ضمن المرحلة الكبرى الأولى: إغلاق واجهة اللاعب)
- **هدف الجلسة:** فصل المعدلات عن الحاسبات، ربط الاعتماد الذري `confirm_calculation_v2` بمعاينة الخصم ومراجعة المخزون وإصدار المعدل، والتحقق من حاسبات المسيرة والتطوير والمشاهير والكتالوج المرجعي.
- **نطاق التنفيذ:** `PW-RAT-01`, `PW-TRN-01`, `PW-HEL-01`, `PW-MRC-02`, `PW-CALC-01`, `PW-EVO-01..03`, `PW-REF-01`
- **المتطلبات الأصلية ومصادرها:** [`docs/PLAYER_WORKSPACE_REQUIREMENTS.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/PLAYER_WORKSPACE_REQUIREMENTS.md) (قسم `Session 3`)، و[`docs/product/IMPLEMENTATION_PLAN.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/IMPLEMENTATION_PLAN.md) (المرحلة الثالثة).

## 2. حالة المشروع قبل التنفيذ
- **ما كان موجوداً:** `SavedTrainingRate` / `TrainingRatesRepository`، `SavedHealingRate` / `HealingRatesRepository`، `TrainingCalculatorEngine`، `HealingCalculatorEngine`، `MarchSpeedupCalculatorEngine`، `CalculatorCloudOperationsService` (مربوط بـ `confirm_calculation_v2` في الخدمة)، و`EvolutionCalculatorScreen` مع جداول المارد 300 والمشاهير.
- **المشكلات والنواقص المكتشفة:**
  1. `_commitTrainingAtomic()` في `lib/calculators/training_calculator_screen.dart` و`_commitHealingAtomic()` في `lib/calculators/screens/healing_calculator_screen.dart` كانا يستدعيان `executeAtomicTrainingOrHealing` دون تمرير `inventoryRevision` أو `rateId` أو `rateVersionUtc`، مما يرفض الاعتماد السحابي عبر `confirm_calculation_v2` عند تفعيل Supabase، ودون عرض نافذة معاينة الخصم قبل الاعتماد.
  2. المسار المحلي في `CalculatorCloudOperationsService.executeAtomicTrainingOrHealing` لم يكن يتحقق من تغير `inventoryRevision` مقارنةً بـ `profile.updatedAt.millisecondsSinceEpoch`.

## 3. شرح كل ميزة بالتفصيل
### أ. الاعتماد الذري للحاسبات (`PW-CALC-01`, `PW-TRN-01`, `PW-HEL-01`)
- **الهدف والمستفيد:** تمكين اللاعب من معاينة تكلفة الموارد والتسريعات قبل خصمها ذرياً من مخزونه دون خصم تلقائي أو مزدوج.
- **مكان الظهور وكيفية الاستخدام:** أسفل نتائج `TrainingCalculatorScreen` و`HealingCalculatorScreen` عبر زر الاعتماد الذري. عند الضغط تظهر نافذة «معاينة الخصم قبل الاعتماد» توضح الدقائق والموارد وعدد الجنود، وبعد التأكيد يُستدعى `executeAtomicTrainingOrHealing` مع `idempotencyKey` ثابت، و`inventoryRevision`، و`rateId`، و`rateVersionUtc`.
- **التحقق والبيانات:** يرفض `TrainingCalculatorEngine.assertTrainableTier` تدريب المدرع العادي؛ ويرفض `CalculatorCloudOperationsService` العملية إذا تغير `inventoryRevision` أو كانت التكلفة غير صالحة أو الرصيد غير كافٍ، ويمنع التكرار عبر `idempotencyKey`.
- **ما تم تنفيذه:** إضافة حوار معاينة الخصم وتمرير `inventoryRevision` و`rateId` و`rateVersionUtc` في شاشتي التدريب والعلاج، وإضافة فحص `inventoryRevision` في المسار المحلي لـ `CalculatorCloudOperationsService`.

### ب. المعدلات والمسيرة والتطوير والكتالوج (`PW-RAT-01`, `PW-MRC-02`, `PW-EVO-01..03`, `PW-REF-01`)
- **المعدلات:** مفصولة في `TrainingRatesRepository` و`HealingRatesRepository` بإصداراتها دون تخزين رصيد التسريعات داخل المعدل.
- **المسيرة:** تدعم الوضعين المباشر والعكسي بقاعدة `floor(t/2)` و`floor(3t/4)`، ومربوطة بمخزون 25%/50% (من الجلسة 2).
- **التطوير والمشاهير والكتالوج:** `EvolutionCalculatorScreen` يعرض الجدول التفاعلي مع التظليل، 3 أوضاع تخفيض، والمشاهير؛ و`UnifiedReferenceCatalogRepository` / `HeroCatalogRepository` تفصل المسودات عن المنشور.

## 4. التعديلات البرمجية
- **الملفات المعدلة:**
  - `lib/calculators/services/calculator_cloud_operations_service.dart` (فحص `inventoryRevision` محلياً).
  - `lib/calculators/training_calculator_screen.dart` (نافذة معاينة الخصم + تمرير `inventoryRevision`, `rateId`, `rateVersionUtc`).
  - `lib/calculators/screens/healing_calculator_screen.dart` (نافذة معاينة الخصم + تمرير `inventoryRevision`, `rateId`, `rateVersionUtc`).
- **الملفات المنشأة/المحذوفة:** لا يوجد.

## 5. تجربة المستخدم
- تجربة التدفق البرمجي لشاشات التدريب والعلاج والتطوير داخل الاختبارات المؤتمتة (دخول الحاسبة، التحقق من إخفاء المدرع في التدريب وربط العملات في العلاج، والتبديل بين أوضاع العرض).
- **التحقق البصري في المتصفح:** لم تتوفر أداة `chrome_devtools` MCP في هذه الجلسة؛ الاعتماد البصري معلق.

## 6. الاختبارات والتحقق
- **`dart analyze`:** `No issues found!`
- **الاختبارات المختارة وسببها:**
  - `test/training_healing_cloud_atomic_test.dart`: التحقق من الخصم الذري و`idempotencyKey` ومنع تدريب المدرع.
  - `test/training_rate_management_test.dart`: حفظ وتحديث وحذف معدلات التدريب.
  - `test/titan_300_evolution_and_discount_test.dart`: جداول التطوير، أوضاع التخفيض، وحجب المسودات.
  - `test/batch4_glory_coins_and_calculators_test.dart`: عملات المجد، الحروب الخمسة، وإخفاء العناصر غير المؤهلة.
- **النتيجة الفعلية:** `40/40` اختباراً ناجحاً (`All tests passed!`).

## 7. مصفوفة المتطلبات
| معرف المتطلب | الوصف | المصدر | الحالة | الملفات المرتبطة | دليل الاختبار | الملاحظات المتبقية |
| :--- | :--- | :--- | :---: | :--- | :--- | :--- |
| `PW-RAT-01` | فصل المعدلات عن الحاسبات | `PLAYER_WORKSPACE_REQUIREMENTS.md` | `IMPLEMENTED_NOT_VISUALLY_VERIFIED` | `lib/calculators/models/troop_training_rate.dart` | `training_rate_management_test.dart` | بانتظار فحص المتصفح |
| `PW-TRN-01` | حاسبة التدريب وتعدد المعدلات | `PLAYER_WORKSPACE_REQUIREMENTS.md` | `IMPLEMENTED_NOT_VISUALLY_VERIFIED` | `lib/calculators/training_calculator_screen.dart` | `training_healing_cloud_atomic_test.dart` | بانتظار فحص المتصفح |
| `PW-HEL-01` | حاسبة العلاج وعنق الزجاجة | `PLAYER_WORKSPACE_REQUIREMENTS.md` | `IMPLEMENTED_NOT_VISUALLY_VERIFIED` | `lib/calculators/screens/healing_calculator_screen.dart` | `batch4_glory_coins_and_calculators_test.dart` | بانتظار فحص المتصفح |
| `PW-MRC-02` | حاسبة المسيرة مباشر وعكسي | `PLAYER_WORKSPACE_REQUIREMENTS.md` | `IMPLEMENTED_NOT_VISUALLY_VERIFIED` | `lib/calculators/screens/march_speedup_screen.dart` | `batch4_glory_coins_and_calculators_test.dart` | بانتظار فحص المتصفح |
| `PW-CALC-01` | الاعتماد الذري و`confirm_calculation_v2` | `PLAYER_WORKSPACE_REQUIREMENTS.md` | `IMPLEMENTED_VERIFIED` | `lib/calculators/services/calculator_cloud_operations_service.dart` | `training_healing_cloud_atomic_test.dart` | فحص سحابي حي عند التفعيل |
| `PW-EVO-01..03` | التطوير الديناميكي والمشاهير والكاش | `PLAYER_WORKSPACE_REQUIREMENTS.md` | `IMPLEMENTED_NOT_VISUALLY_VERIFIED` | `lib/calculators/screens/evolution_calculator_screen.dart` | `titan_300_evolution_and_discount_test.dart` | بانتظار فحص المتصفح |
| `PW-REF-01` | الكتالوج المرجعي والبيانات الناقصة | `PLAYER_WORKSPACE_REQUIREMENTS.md` | `NEEDS_OWNER_DECISION` | `lib/evolution/models/unified_reference_catalog.dart` | `docs/PLAYER_WORKSPACE_REQUIREMENTS.md` | بانتظار بيانات المالك الأصلية |

## 8. المشكلات والنواقص والقرارات
- **البيانات الأصلية الناقصة (`PW-REF-01`):** قاعدة التقريب في التطوير وجداول الأبطال/البطاقات/الأسلحة الكاملة بانتظار مصدر رسمي من المالك (البنية جاهزة دون اختراع بيانات).

## 9. معلومات Git
- **Commit قبل الجلسة:** `559fd02`
- **Commit بعد الجلسة:** *(يُحدّث فور الـ Commit التالي مباشرةً في سجل Git)*
- **حالة الرفع إلى GitHub:** متوقف مؤقتاً بسبب تعذر DNS (`Could not resolve host: github.com`).

## 10. ملخص المراجعة المستقلة
- **الحالة:** `PENDING_INDEPENDENT_REVIEW`
- **نقاط المراجعة المطلوبة من Codex:** فحص تمرير `inventoryRevision`, `rateId`, `rateVersionUtc` من شاشتي التدريب والعلاج إلى `CalculatorCloudOperationsService.executeAtomicTrainingOrHealing` وفحص عدم مطابقة `inventoryRevision` عند تغير المخزون.
