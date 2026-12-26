# TASK_DISPATCHER.md — مرجع توجيه المهام وتنسيق التخصصات

> **الغرض:** مرجع تفصيلي لجدول التوجيه، تسلسل التنفيذ الهندسي، وآلية فض التعارضات عند التعامل مع المهام المعقدة.

---

## 1. مصفوفة التوجيه التلقائي (Routing Matrix)

| نوع المهمة | المهارات المستدعاة تلقائياً (On-Demand) | المهارات المستبعدة (لا تُحمّل) |
| :--- | :--- | :--- |
| **تصميم شاشة جديدة** | `product-requirements-and-change`, `ui-ux-design-system`, `arabic-rtl-and-responsive`, `flutter-architecture-and-state`, `testing-and-quality-gates` | `supabase-postgres-and-data`, `auth-rbac-and-rls-security` (إلا إذا مست بيانات محمية) |
| **إصلاح صلاحيات مساعد المنسق** | `auth-rbac-and-rls-security`, `supabase-postgres-and-data`, `testing-and-quality-gates` (+ `product-requirements-and-change` لتحديث التوثيق) | `ui-ux-design-system` (لا يُكتفى بإخفاء UI)، `performance-and-operations` |
| **إنشاء حاسبة جديدة (مثل العلاج)** | `product-requirements-and-change`, `flutter-architecture-and-state`, `ui-ux-design-system`, `arabic-rtl-and-responsive`, `testing-and-quality-gates` | `supabase-postgres-and-data` (الحاسبات محلية نقية) |
| **تحسين جدول بيانات الحرب** | `data-tables-and-custom-templates`, `war-operations-and-coordinator-ux`, `arabic-rtl-and-responsive`, `flutter-architecture-and-state`, `testing-and-quality-gates` (+ `performance-and-operations` / `auth-rbac-and-rls-security` عند الحاجة) | المهارات غير المرتبطة مثل `supabase-postgres-and-data` إذا لم تتغير الاستعلامات |
| **إنشاء/تعديل قالب جدول مخصص** | `data-tables-and-custom-templates` (+ `references/template-safety-policy.md`), `auth-rbac-and-rls-security`, `supabase-postgres-and-data`, `ui-ux-design-system`, `testing-and-quality-gates` | `war-operations-and-coordinator-ux` (إن لم يرتبط بواجهة الحرب) |
| **تطوير واجهة المنسق (Desktop/Mobile)** | `war-operations-and-coordinator-ux` (+ `references/coordinator-desktop-vs-mobile.md`), `data-tables-and-custom-templates`, `arabic-rtl-and-responsive`, `ui-ux-design-system`, `flutter-architecture-and-state`, `testing-and-quality-gates` (+ `performance-and-operations`) | مهارات غير مرتبطة بالمجال |
| **إصلاح بطء شاشة اللاعبين** | `performance-and-operations`, `supabase-postgres-and-data`, `flutter-architecture-and-state`, `testing-and-quality-gates` | `ui-ux-design-system`, `war-operations-and-coordinator-ux` |
| **إنشاء/تعديل تسجيل الدخول والجلسات** | `auth-rbac-and-rls-security`, `supabase-postgres-and-data`, `flutter-architecture-and-state`, `testing-and-quality-gates` | `data-tables-and-custom-templates`, `war-operations-and-coordinator-ux` |
| **مراجعة المشروع بالكامل** | تقسيم مرحلي (Phase-by-Phase): حزمة الأمان وDB ← حزمة المعمارية والحاسبات ← حزمة الواجهات والجداول ← حزمة الاختبارات والأداء (مع تجميع التقرير) | **ممنوع** تحميل الـ 10 مهارات في خطوة واحدة |

---

## 2. تسلسل التنفيذ الهندسي ومنع التعارض
1. **التسلسل الافتراضي للميزات المتكاملة:**
   `product-requirements-and-change` ← `supabase-postgres-and-data` + `auth-rbac-and-rls-security` ← `flutter-architecture-and-state` ← `ui-ux-design-system` + `arabic-rtl-and-responsive` + (`data-tables-and-custom-templates` / `war-operations-and-coordinator-ux`) ← `testing-and-quality-gates` ← تحديث الوثائق المتأثرة.
2. **فض التعارضات:**
   - تُطبق أولوية `.project/SPEC_INDEX.md` (§1).
   - إذا اقترحت مهارتان حلين متعارضين: يُعتمد الحل المتوافق مع `ARCHITECTURE.md` وقرارات `DECISIONS_LOG.md`؛ وإن كان التعارض قرار منتج غير محسوم يُسجّل في `.project/OPEN_DECISIONS.md` ويتوقف التنفيذ عند نقطة القرار.
