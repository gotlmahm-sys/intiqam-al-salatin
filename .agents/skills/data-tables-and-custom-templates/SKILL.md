---
name: data-tables-and-custom-templates
description: >-
  Use when designing, building, or modifying dense data tables, data grids, comparison tables,
  aggregations/totals, pagination, null-vs-zero handling, or custom user-defined table templates
  (DynamicWarTablesService, DynamicTableDesignerScreen) with safe field types and schema versioning.
---

# هندسة جداول البيانات والقوالب المخصصة (Data Tables & Custom Templates)

- **اسم التخصص:** هندسة جداول البيانات الكثيفة والقوالب الديناميكية الآمنة.
- **نطاق المسؤولية:** تصميم بنية الصفوف والأعمدة، التثبيت (Sticky Headers/Columns)، التمرير الأفقي/الرأسي، الفرز والتصفية والبحث، الإجماليات والمقارنات، التمييز الصارم بين `null` و`0` و`inherited`، الأداء مع البيانات الكبيرة، والقوالب المخصصة الآمنة دون SQL ديناميكي.
- **متى يُستدعى:** عند بناء أو تعديل أي جدول بيانات كثيف (حروب، إحصائيات، مقارنات، ترتيب) أو مصمم القوالب المخصصة (`DynamicWarTablesService`, `DynamicTableDesignerScreen`).
- **متى لا يُستدعى:** في الشاشات البسيطة الخالية من الجداول الكثيفة أو القوالب الديناميكية.
- **المدخلات المطلوبة:** الأعمدة ومصادرها، أحجام البيانات المتوقعة، صلاحيات الرؤية والتعديل لكل عمود، الجهاز (كمبيوتر/موبايل).
- **الوثائق المركزية للقراءة:**
  - `.project/SPEC_INDEX.md` (بند 21) و`.project/CHANGE_IMPACT_MAP.md` (§2)
  - `DECISIONS_LOG.md` (D-12, D-38) و`lib/features/services/dynamic_war_tables_service.dart`
  - المراجع الداخلية لهذه المهارة: [references/template-safety-policy.md](./references/template-safety-policy.md) و[references/dense-table-patterns.md](./references/dense-table-patterns.md)
- **خطوات العمل:**
  1. تحديد الأعمدة الثابتة (مثل اسم اللاعب/المورد/الرتبة) في أقصى اليمين (RTL) وتثبيتها أفقياً عند التمرير، وتثبيت رأس الجدول رأسياً مع تمييزه بصرياً وفواصل أفقية وتظليل متناوب عند الحاجة.
  2. فرض `FontFeature.tabularFigures()` ومحاذاة LTR للأرقام مع فاصل آلاف (`1,250,000.50`) دون تخزين فواصل العرض كنص رقمي، وتنسيق موحد (`1K/1M/1B` أو رقم كامل حسب وحدة العرض دون تغيير القيمة الرياضية `D-03`).
  3. **قاعدة القيم (`D-12`, `D-38`):** `null` = غير مدخل (`—`)، `0` = صفر صريح، `inherited` = قيمة مرحّلة مميزة بصرياً؛ يُمنع تحويل `null` إلى `0` في الإحصائيات.
  4. **أمان القوالب:** حصر أنواع الحقول في الأنواع الآمنة المعتمدة فقط (`Text`, `Number`, `Duration`, `Select`, `Checkbox`, و`Date/Time` عند اعتماده `OD-05`)، ومنع تنفيذ أي SQL ديناميكي أو تعديل بنية DB من القالب.
  5. **إصدارات القوالب:** حفظ `schema_version` وحالة النشر (`draft/published/archived`) والتحقق من توافق البيانات السابقة (`OD-06`).
- **معايير القبول والاختبارات:** اجتياز بنود الجودة 17–30 في `.project/QUALITY_GATES.md`، واختبارات التحقق من القوالب وصلاحيات الأعمدة والأداء مع قوائم كبيرة.
- **التنسيق مع:** `war-operations-and-coordinator-ux`, `arabic-rtl-and-responsive`, `auth-rbac-and-rls-security`, `supabase-postgres-and-data`.
- **المراجع الموثوقة:** Flutter `DataTable` / `TwoDimensionalScrollView`, و`DynamicWarTablesService` & `UnifiedFeatureService`.
