---
name: war-operations-and-coordinator-ux
description: >-
  Use when designing or modifying war data entry, coordinator workspace
  (CoordinatorWorkspaceScreen), coordinator review queue, opponent tracking,
  or differentiating Coordinator Desktop (multi-column comparison grid) vs
  Coordinator Mobile (priority cards and quick war entry) in انتقام السلاطين.
---

# عمليات الحرب وتجربة المنسق حسب الجهاز (War Operations & Coordinator UX)

- **اسم التخصص:** تجربة إدخال ومتابعة بيانات الحرب وهندسة واجهة المنسق (كمبيوتر مقابل موبايل).
- **نطاق المسؤولية:** متابعة التزام اللاعبين (من أدخل/من لم يدخل)، مراجعة واعتماد/رفض الإدخالات، مقارنة اللاعبين، إجماليات المملكة، بيانات الجيش والخسائر والعلاج، التمييز بين القيمة الأصلية والجديدة والمرحّلة، وتصميم واجهات المنسق المختلفة جذرياً بين الكمبيوتر والموبايل مع وحدة مصدر البيانات والمنطق والصلاحيات.
- **متى يُستدعى:** عند تطوير أو تحسين شاشات الحرب (`lib/war/`), مساحة عمل المنسق (`lib/coordinator/`), إدخال بيانات الحرب، أو متابعة الخصوم.
- **متى لا يُستدعى:** في الحاسبات المحلية البحتة أو شاشات المصادقة العامة.
- **المدخلات المطلوبة:** نوع الحرب (`WarType`)، دور المستخدم (منسق/مساعد مقيد/لاعب)، الجهاز المستهدف.
- **الوثائق المركزية للقراءة:**
  - `.project/SPEC_INDEX.md` (بند 19، 22)
  - `DECISIONS_LOG.md` (D-36 إلى D-40، D-106) و`PROJECT_SPEC.md` (تدفقات 5–8)
  - المرجع المتخصص: [references/coordinator-desktop-vs-mobile.md](./references/coordinator-desktop-vs-mobile.md)
- **خطوات العمل:**
  1. **وحدة المصدر والمنطق:** استخدام نفس `UnifiedWarService` / `OfflineFirstWarRepository` / `RBAC` على الجهازين دون تكرار منطق.
  2. **واجهة الكمبيوتر (Desktop):** عرض اللاعبين في صفوف والبيانات في أعمدة، مقارنة متعددة الأعمدة، شريط KPI والإجماليات والفلاتر، تثبيت عمود اللاعب ورأس الجدول، ودعم المراجعة/الإدخال الجماعي.
  3. **واجهة الموبايل (Mobile):** إعادة تنظيم المحتوى حسب أولوية الميدان (حالة الإدخال، القيم الحرجة أولاً)، استخدام بطاقات أو صفوف مختصرة مع فتح التفاصيل عند الطلب، إدخال سريع بدون تمرير أفقي مزعج، ومنع ضياع البيانات غير المحفوظة عند التنقل.
  4. **الوضوح التكتيكي:** التمييز البصري بين القيمة الأصلية (`baseline`) والجديدة (`submitted`) والمرحّلة (`inherited`)، مع إظهار وقت التحديث (`GMT 24h`) وهوية المدخل (اللاعب أم المنسق بالنيابة).
  5. التحقق من القيم الشاذة أو غير المتوقعة دون إجبار اللاعب على أصفار وهمية.
- **معايير القبول والاختبارات:** اختبارات UX/Widget منفصلة لمقاسي Desktop وMobile، والتأكد من عدم فقدان أي وظيفة أو صلاحية بين الجهازين.
- **التنسيق مع:** `data-tables-and-custom-templates`, `arabic-rtl-and-responsive`, `ui-ux-design-system`, `auth-rbac-and-rls-security`.
- **المراجع الموثوقة:** `DECISIONS_LOG.md` (D-106), `lib/coordinator/screens/coordinator_workspace_screen.dart`, `lib/war/widgets/player_war_view.dart`.
