# SKILL_REGISTRY.md — سجل المهارات المعتمدة وتقييم مصادر GitHub

> **القاعدة:** سقف المكتبة 9–12 مهارة مركّزة في `.agents/skills/` مع ملفات `references/` عند الحاجة.

---

## 1. مكتبة المهارات النشطة (10 مهارات مركّزة — Verified & Active)

| # | اسم المهارة (`name`) | المصدر | التخصصات المغطاة |
| :-: | :--- | :--- | :--- |
| 1 | `product-requirements-and-change` | داخلية (مبنية على `PROJECT_SPEC.md` + `AI_RULES.md`) | هندسة المتطلبات، قصص المستخدم، معايير القبول، تحليل أثر التغيير، Doc-as-Code |
| 2 | `ui-ux-design-system` | مهجّنة (مستلهمة من معايير `anthropics/skills` + ثوابت الهوية البصرية) | الهوية البصرية الإلزامية (`#1746A2`, `IBM Plex Sans Arabic`, Compact UI)، تدفقات المستخدم، حالات الفراغ/الخطأ/التحميل، الوصولية |
| 3 | `arabic-rtl-and-responsive` | مهجّنة (مكيفة من `antigravity-arabic-rtl` + `arabic-rtl-fixer-ai-skill` لبيئة Flutter) | RTL الأصيل، BiDi (LTR للأرقام/UID/Email)، `EdgeInsetsDirectional`، معمارية المعلومات حسب الجهاز |
| 4 | `flutter-architecture-and-state` | مهجّنة (مبادئ DAG من `zakariaf/Flutter-Skills` مكيفة لـ `ARCHITECTURE.md`) | Feature-First، Pure Dart Engines، `ChangeNotifier`/`ValueNotifier`، التنقل، `StorageScopeResolver` |
| 5 | `data-tables-and-custom-templates` | داخلية متخصصة (مرجع Flutter `DataTable`/`tabularFigures` + `DynamicWarTablesService`) | هندسة الجداول الكثيفة، التثبيت/الفرز/التصفية، Null vs Zero، القوالب الديناميكية الآمنة، الإصدارات |
| 6 | `war-operations-and-coordinator-ux` | داخلية متخصصة (مبنية على `UnifiedWarService` + `DECISIONS_LOG.md` D-36..D-40, D-106) | إدخال بيانات الحرب، واجهة المنسق (Desktop Grid vs Mobile Priority Cards)، القيمة الأصلية/الجديدة/المرحّلة |
| 7 | `supabase-postgres-and-data` | معتمدة ومكيفة من `supabase/agent-skills` (`supabase-postgres-best-practices`) | PostgreSQL 17، تصميم الجداول، الفهارس، JSONB، مسودات Migrations المحلية، سلامة البيانات، النسخ الاحتياطي |
| 8 | `auth-rbac-and-rls-security` | مهجّنة (`supabase/agent-skills` + `supabase-rls-policies` + `ARCHITECTURE.md` §4) | المصادقة، الجلسات (12h)، الأدوار (7+1)، عزل الممالك، RLS الصارم، Rate Limiting، `security_audit_log` |
| 9 | `testing-and-quality-gates` | مهجّنة (انضباط الاختبارات من `zakariaf/Flutter-Skills` + معايير المشروع) | Unit/Widget/Integration/E2E، اختبارات RLS وRTL والجداول والقوالب، `dart analyze` و`flutter test` |
| 10 | `performance-and-operations` | مهجّنة (`supabase-postgres-best-practices` + `firebase.json` + `BootstrapContextService`) | أداء Flutter Web، أداء الاستعلامات، التخزين المؤقت، المراقبة، CI/CD، Firebase Hosting |

---

## 2. سجل تقييم مصادر GitHub (Verification Audit)

| المصدر / المهارة | التصنيف | سبب القبول أو الرفض |
| :--- | :---: | :--- |
| `anthropics/skills` (بنية `SKILL.md` وProgressive Disclosure) | **Verified** | المعيار الرسمي لملفات `SKILL.md` ومجلدات `references/`؛ آمن وخالٍ من السكربتات الخطيرة. |
| `supabase/agent-skills` (`supabase` + `supabase-postgres-best-practices`) | **Verified** | مصدر رسمي من Supabase؛ يغطي PostgreSQL وRLS (`security_invoker`) والفهارس وJSONB. |
| `zakariaf/Flutter-Skills` (`flutter-architecture`, `testing-strategy`) | **Needs Review → Adapted** | مفيد في هيكلة Feature-First وانضباط الاختبارات، لكنه **يفرض Riverpod 3.x ويمنع ChangeNotifier** مما يتعارض مع `ARCHITECTURE.md`؛ لذا اعتمدنا مبادئه الهندسية مع استبدال إدارة الحالة بما يطابق المشروع. |
| `haithem-rtibi/antigravity-arabic-rtl` & `ibadwi/arabic-rtl-fixer-ai-skill` | **Needs Review → Adapted** | قواعد BiDi والترتيب المنطقي ممتازة، لكنها موجهة للويب/CSS؛ تم تكييفها لمكونات Flutter (`Directionality`, `EdgeInsetsDirectional`, `tabularFigures()`). |
| `github/awesome-copilot` (`supabase-rls-policies`) | **Needs Review → Merged** | مفيد لاختبارات العزل والـ RLS؛ تم دمجه في `auth-rbac-and-rls-security`. |
| `rmyndharis/antigravity-skills` | **Rejected (Bulk)** | مستودع ضخم (مئات المهارات العامة) يتجاوز سقف 9–12 مهارة ولا يلتزم بهوية المشروع أو بيئة Flutter + Supabase + RTL. |
| `devdanalmag/antigravity-designer` | **Rejected** | المستودع غير موجود أو غير متاح عاماً بالاسم المحدد في GitHub عند الفحص؛ يُمنع الاعتماد على مصدر غير متحقق منه. |
