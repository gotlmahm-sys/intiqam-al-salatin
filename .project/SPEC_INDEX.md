# SPEC_INDEX.md — الفهرس المركزي لمواصفات المشروع ومراجعه
> **المشروع:** انتقام السلاطين – انتقام جديد (`intiqam_flutter`)
> **الغرض:** نقطة الدخول الخفيفة الوحيدة لمعرفة مصدر الحقيقة لكل مجال دون تحميل جميع الوثائق في كل مهمة.

---

## 1. هرم أولوية مصادر الحقيقة (Source of Truth Hierarchy)
عند وجود تعارض، تُطبّق الأولوية التالية من الأعلى إلى الأدنى (ولا يُعتمد الكود الحالي كمرجع لتعريف المنتج المطلوب):
1. **قرارات المالك الصريحة والمعتمدة** (أحدثها الثوابت الإلزامية في تأسيس المنظومة + `DECISIONS_LOG.md`).
2. **`AI_RULES.md`** (القواعد الإلزامية الـ 11 وبروتوكول التحقق).
3. **`docs/product/INTIQAM_PRODUCT_MASTER_SPEC.md`** (المرجع المركزي الدائم للمنتج وتجربة المستخدم والشاشات والقبول — الأقسام 1–16؛ تتقدم عليه القرارات الصريحة الأحدث في `DECISIONS_LOG.md`).
4. **`PROJECT_SPEC.md`** (المواصفات المركزية، الأدوار، تدفقات العمل 1–11، نطاق MVP).
4. **`ARCHITECTURE.md`** (الطبقات، مستويات التخزين الثلاثة، RBAC، RLS، UTC، القفل التفاؤلي).
5. **`FEATURES_MAP.md` & `docs/architecture/FEATURE_WORKFLOW_REGISTRY.md` & `docs/architecture/MASTER_PROJECT_MAP.md`** (ربط الميزات بالكود والجداول والاختبارات، والخريطة الشاملة للمشروع).
6. **التنفيذ الفعلي (`lib/`, `supabase/migrations/`)** — يصف الحالة القائمة `[Existing]` فقط، وإذا تعارض مع قرار معتمد يُسجَّل التعارض دون تعديل القرار تلقائياً.

---

## 2. تصنيف حالة المعلومات (Information Status Tags)
- **`[Confirmed]`**: مؤكدة من الكود أو قاعدة البيانات أو الوثائق المعتمدة.
- **`[Approved]`**: معتمدة رسمياً من المالك.
- **`[Existing]`**: موجودة في التنفيذ الحالي (تُعامل كحالة راهنة لا كمتطلب نهائي).
- **`[Proposed]`**: مقترحة ولم تُعتمد بعد.
- **`[Open]`**: تحتاج إلى قرار من المالك (مسجلة في `.project/OPEN_DECISIONS.md`).
- **`[Deprecated]`**: قديمة أو مستبدلة ولا ينبغي استخدامها.

---

## 3. فهرس المجالات الثلاثين (30-Domain Reference Index)

| # | المجال | مصدر الحقيقة الأساسي | الحالة | المهارات المرتبطة |
| :---: | :--- | :--- | :---: | :--- |
| 1 | Project Vision and Goals | `PROJECT_SPEC.md` (§1) + `README.md` | `[Approved]` | `product-requirements-and-change` |
| 2 | Product Scope and Requirements | `PROJECT_SPEC.md` (تصنيف الميزات + MVP) | `[Approved]` | `product-requirements-and-change` |
| 3 | Features and Modules | `FEATURES_MAP.md` + `docs/architecture/FEATURE_WORKFLOW_REGISTRY.md` + `docs/architecture/MASTER_PROJECT_MAP.md` | `[Confirmed]` | `product-requirements-and-change`, `flutter-architecture-and-state` |
| 4 | Sitemap and Navigation | `lib/main_navigation_shell.dart` + `DECISIONS_LOG.md` (D-22, D-79) | `[Existing]` | `ui-ux-design-system`, `flutter-architecture-and-state` |
| 5 | Roles and Permission Matrix | `PROJECT_SPEC.md` (§1) + `ARCHITECTURE.md` (§4) + `DECISIONS_LOG.md` (D-41, D-48, D-51) | `[Approved]` | `auth-rbac-and-rls-security` |
| 6 | User Journeys and Workflows | `PROJECT_SPEC.md` (§2 Workflows 1–11) | `[Approved]` | `product-requirements-and-change`, `ui-ux-design-system` |
| 7 | UI/UX Guidelines | ثوابت الهوية البصرية (أزرق ملكي `#1746A2`، Compact UI) + `DECISIONS_LOG.md` (D-25) | `[Approved]` | `ui-ux-design-system` |
| 8 | Design System | ثوابت الهوية البصرية (`IBM Plex Sans Arabic`, `#1746A2`, `#F5F6F9`, `tabularFigures()`) في `lib/theme.dart` و`web/index.html` | `[Approved]` | `ui-ux-design-system` |
| 9 | Responsive and RTL Specifications | ثوابت المشروع (RTL افتراضي + LTR للأرقام/UID/Email) + `ARCHITECTURE.md` (§1.4) | `[Approved]` | `arabic-rtl-and-responsive` |
| 10 | System Architecture | `ARCHITECTURE.md` (§1–§3) | `[Approved]` | `flutter-architecture-and-state`, `supabase-postgres-and-data` |
| 11 | Flutter Architecture | `ARCHITECTURE.md` (§3: Feature-First + `ChangeNotifier`/`ValueNotifier`) | `[Approved]` | `flutter-architecture-and-state` |
| 12 | Database Schema and Relationships | `supabase/migrations/` (36 ملف ترحيل) + `FEATURES_MAP.md` | `[Existing]` | `supabase-postgres-and-data` |
| 13 | API and Repository Contracts | `lib/*/services/*repository*.dart` + `docs/architecture/FEATURE_WORKFLOW_REGISTRY.md` | `[Existing]` | `flutter-architecture-and-state`, `supabase-postgres-and-data` |
| 14 | Authentication and Identity Model | `ARCHITECTURE.md` (§4) + `DECISIONS_LOG.md` (D-46, D-60, D-61) | `[Approved]` | `auth-rbac-and-rls-security` |
| 15 | Authorization and Permission Model | `ARCHITECTURE.md` (§4.1, §4.3) + `lib/rbac/` + `lib/features/screens/permission_center_screen.dart` | `[Approved]` | `auth-rbac-and-rls-security` |
| 16 | Session Lifecycle and Management | `DECISIONS_LOG.md` (D-60: تجديد كل 12 ساعة) + `lib/core/services/session_lifecycle_service.dart` | `[Approved]` | `auth-rbac-and-rls-security` |
| 17 | RLS and Multi-Tenant Isolation | `ARCHITECTURE.md` (§4.2) + `supabase/migrations/` (خصوصاً `20261129000000`, `20261206000001`) | `[Approved]` | `auth-rbac-and-rls-security`, `supabase-postgres-and-data` |
| 18 | API Security and Rate Limiting | `lib/auth/services/login_rate_limiter_service.dart` + `20261206000002_registry_complete_metrics_and_rate_limit.sql` | `[Confirmed]` | `auth-rbac-and-rls-security` |
| 19 | Business Rules and Validation | `DECISIONS_LOG.md` (D-02, D-12, D-16, D-36, D-37, D-38) + `PROJECT_SPEC.md` | `[Approved]` | `product-requirements-and-change`, `war-operations-and-coordinator-ux` |
| 20 | Game Mechanics and Calculation Rules | `lib/calculators/*_engine.dart` + `lib/war/war_stats_engine.dart` + `DECISIONS_LOG.md` (D-13, D-14, D-16) | `[Confirmed]` | `flutter-architecture-and-state`, `testing-and-quality-gates` |
| 21 | Data Tables and Custom Templates | `lib/features/services/dynamic_war_tables_service.dart` + `lib/coordinator/screens/dynamic_table_designer_screen.dart` | `[Existing]` | `data-tables-and-custom-templates` |
| 22 | Coordinator Desktop and Mobile UX | `lib/coordinator/screens/coordinator_workspace_screen.dart` + قواعد الفصل بين الجهازين | `[Existing]` / `[Approved]` | `war-operations-and-coordinator-ux`, `arabic-rtl-and-responsive` |
| 23 | Testing Strategy and Test Matrix | `ARCHITECTURE.md` (§9) + `test/` (79 ملف اختبار) + `.project/QUALITY_GATES.md` | `[Approved]` | `testing-and-quality-gates` |
| 24 | Performance and Observability | `lib/core/services/bootstrap_context_service.dart` + `ARCHITECTURE.md` (§1.2) | `[Existing]` | `performance-and-operations` |
| 25 | Deployment and Release Strategy | `firebase.json` (`build/web`) + `AI_RULES.md` (قاعدة 5: حظر النشر دون إذن) | `[Approved]` | `performance-and-operations` |
| 26 | Backup and Recovery Considerations | `lib/core/services/local_backup_service.dart` + `lib/profile/screens/backup_restore_screen.dart` | `[Existing]` | `supabase-postgres-and-data`, `performance-and-operations` |
| 27 | Architecture Decision Records | `DECISIONS_LOG.md` (§1: D-01 إلى D-106+) | `[Approved]` | `product-requirements-and-change` |
| 28 | Open Questions and Pending Decisions | `.project/OPEN_DECISIONS.md` + `DECISIONS_LOG.md` (§2: Q-34, Q-36) | `[Open]` | `product-requirements-and-change` |
| 29 | Change Impact Map | `.project/CHANGE_IMPACT_MAP.md` + `docs/architecture/FEATURE_WORKFLOW_REGISTRY.md` (§2) | `[Approved]` | `product-requirements-and-change` |
| 30 | Implementation Roadmap | `docs/product/IMPLEMENTATION_PLAN.md` (تم استبدال إشارات `MVP_IMPLEMENTATION_PLAN.md` باعتماد `OD-04`) | `[Approved]` | `product-requirements-and-change` |

---

## 4. سجل التعارضات المكتشفة بين الوثائق والتنفيذ (Conflict Log)
1. **الهوية البصرية (`OD-03` — تم الحل في المرحلة الأولى):** تم تحديث `lib/theme.dart` و`web/index.html` و`pubspec.yaml` لتطبيق `#1746A2` و`#F5F6F9` و`IBM Plex Sans Arabic` و`tabularFigures()`.
2. **خطة التنفيذ (`OD-04` — تم الحل في المرحلة الأولى):** تم تحديث جميع الإشارات إلى `docs/product/IMPLEMENTATION_PLAN.md`.

---

## 5. قواعد تحديث المواصفات ومنع التعارض
- **Doc-as-Code (`AI_RULES.md` قاعدة 10):** أي تغيير برمجي يجب أن يحدّث الجزء المرتبط فقط في `FEATURES_MAP.md` و`DECISIONS_LOG.md` و`FEATURE_WORKFLOW_REGISTRY.md`.
- **لا تكرار:** يُحظر نسخ محتوى `PROJECT_SPEC.md` أو `ARCHITECTURE.md` داخل المهارات؛ المهارات تشير إلى الأقسام بالاسم فقط.
- **لا تعديل تلقائي للقرارات المعتمدة:** إذا خالف الكود قراراً معتمداً، يُبلّغ المالك ويُفتح بند في `.project/OPEN_DECISIONS.md`.

---

## 6. وثائق المنتج الشاملة (Master Product Documentation — `docs/product/`)
- **المرجع المركزي الدائم للمنتج وتجربة المستخدم (16 قسماً):** [`docs/product/INTIQAM_PRODUCT_MASTER_SPEC.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/INTIQAM_PRODUCT_MASTER_SPEC.md)
- **الفهرس الرئيسي لوثائق المنتج:** [`docs/product/MASTER_PRODUCT_DOCUMENTATION_INDEX.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/MASTER_PRODUCT_DOCUMENTATION_INDEX.md)
- **مواصفات المنتج المستهدف:** [`docs/product/MASTER_PRODUCT_SPECIFICATION.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/MASTER_PRODUCT_SPECIFICATION.md)
- **مرجع التنفيذ الحالي:** [`docs/product/CURRENT_IMPLEMENTATION_REFERENCE.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/CURRENT_IMPLEMENTATION_REFERENCE.md)
- **التدفقات والمعمارية المنطقية:** [`docs/product/SYSTEM_FLOWS_AND_ARCHITECTURE.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/SYSTEM_FLOWS_AND_ARCHITECTURE.md)
- **سجل القرارات والمخاطر ومعايير القبول:** [`docs/product/PRODUCT_DECISIONS_AND_ACCEPTANCE.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/PRODUCT_DECISIONS_AND_ACCEPTANCE.md)
- **خطة التنفيذ الشاملة (5 مراحل):** [`docs/product/IMPLEMENTATION_PLAN.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/IMPLEMENTATION_PLAN.md)
