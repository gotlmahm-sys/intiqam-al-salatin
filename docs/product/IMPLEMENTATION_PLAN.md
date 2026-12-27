# IMPLEMENTATION_PLAN.md — خطة التنفيذ الشاملة للمشروع على خمس مراحل

> **المشروع:** انتقام السلاطين — انتقام جديد (`intiqam_flutter`)  
> **تاريخ الإنشاء:** 2026-12-25  
> **الغرض:** خارطة الطريق التنفيذية الموحدة لاستكمال المشروع بالكامل على خمس مراحل مترابطة، بحيث تكون كل مرحلة قابلة للتنفيذ المستقل من محادثة جديدة في Antigravity، وتنتهي بنسخة حقيقية قابلة للتشغيل والاختبار على الكمبيوتر والهاتف.

---

## 1. المقدمة والوثائق المرجعية

تُنظّم هذه الوثيقة تنفيذ المنصة الإدارية والتحليلية والتكتيكية «انتقام السلاطين — انتقام جديد» (`Flutter Web-First` + `Supabase PostgreSQL/Auth/RLS/Edge Functions` + `Firebase Hosting` عبر `build/web`) بالبناء على المشروع القائم، ودون إعادة إنشائه من الصفر أو اختراع قواعد غير معتمدة.

### الوثائق المرجعية المعتمدة (تُقرأ حسب الحاجة عبر نظام التحميل عند الطلب)
- **توجيه المهام والمهارات:** [`.agents/rules/task-dispatcher.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/.agents/rules/task-dispatcher.md)
- **فهرس المواصفات وهرم الأولوية:** [`.project/SPEC_INDEX.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/.project/SPEC_INDEX.md)
- **سجل القرارات المفتوحة:** [`.project/OPEN_DECISIONS.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/.project/OPEN_DECISIONS.md)
- **بوابات الجودة الـ 30:** [`.project/QUALITY_GATES.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/.project/QUALITY_GATES.md)
- **خريطة أثر التغيير:** [`.project/CHANGE_IMPACT_MAP.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/.project/CHANGE_IMPACT_MAP.md)
- **الخريطة الشاملة للمشروع:** [`docs/architecture/MASTER_PROJECT_MAP.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/architecture/MASTER_PROJECT_MAP.md)
- **الفهرس الرئيسي لوثائق المنتج:** [`docs/product/MASTER_PRODUCT_DOCUMENTATION_INDEX.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/MASTER_PRODUCT_DOCUMENTATION_INDEX.md)
- **مواصفات المنتج المستهدف:** [`docs/product/MASTER_PRODUCT_SPECIFICATION.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/MASTER_PRODUCT_SPECIFICATION.md)
- **مرجع التنفيذ الحالي:** [`docs/product/CURRENT_IMPLEMENTATION_REFERENCE.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/CURRENT_IMPLEMENTATION_REFERENCE.md)
- **التدفقات والمعمارية المنطقية:** [`docs/product/SYSTEM_FLOWS_AND_ARCHITECTURE.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/SYSTEM_FLOWS_AND_ARCHITECTURE.md)
- **القرارات والمخاطر ومعايير القبول:** [`docs/product/PRODUCT_DECISIONS_AND_ACCEPTANCE.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/PRODUCT_DECISIONS_AND_ACCEPTANCE.md)
- **المواصفات والقرارات الأساسية:** [`AI_RULES.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/AI_RULES.md)، [`PROJECT_SPEC.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md)، [`ARCHITECTURE.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/ARCHITECTURE.md)، [`DECISIONS_LOG.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/DECISIONS_LOG.md)، [`FEATURES_MAP.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/FEATURES_MAP.md).

> **ملاحظة وثائقية مسجلة (`OD-04`):** الوثيقة القديمة `MVP_IMPLEMENTATION_PLAN.md` محذوفة في شجرة العمل (`D`)؛ وتُعد `docs/product/IMPLEMENTATION_PLAN.md` المرجع التنفيذي البديل الموحد لحين حسم `OD-04` وتحديث الإشارات في `AI_RULES.md` و`PROJECT_SPEC.md` بموافقة المالك.

---

## 2. قواعد الأولوية وحل التعارضات وقواعد حماية المشروع

### 2.1 هرم أولوية مصادر الحقيقة (عند التعارض)
1. **قرارات المالك الصريحة والمعتمدة** (`DECISIONS_LOG.md` + الثوابت الإلزامية).
2. **`AI_RULES.md`** (القواعد الإلزامية الـ 11).
3. **`PROJECT_SPEC.md`** و**`MASTER_PRODUCT_SPECIFICATION.md`**.
4. **`ARCHITECTURE.md`** و**`SYSTEM_FLOWS_AND_ARCHITECTURE.md`**.
5. **`FEATURES_MAP.md`** و**`docs/architecture/MASTER_PROJECT_MAP.md`**.
6. **التنفيذ الفعلي (`lib/`, `supabase/migrations/`)** — يُعامل كـ `[Existing]` فقط ولا يُعتمد لتعريف المتطلب النهائي.

### 2.2 قواعد حماية المشروع الإلزامية (في جميع المراحل)
1. **عدم إعادة إنشاء المشروع** أو استبداله بمشروع جديد.
2. **عدم حذف أو تعديل الترحيلات القديمة** في `supabase/migrations/`؛ أي تعديل قاعدة بيانات ضروري يتم بترحيلات جديدة **Forward-only** فقط.
3. **حظر `DB Reset` أو `DROP` أو `TRUNCATE` أو `Live Seeders`** على قاعدة البيانات الحية.
4. **حظر وضع الأسرار والمفاتيح** في الكود أو ملفات البناء أو مجلدات مزامنة Google Drive (`.env` مستبعد في `.gitignore`).
5. **حظر `git push` أو النشر الإنتاجي (`firebase deploy`)** دون موافقة صريحة من صاحب المشروع.
6. **عدم تغيير قواعد اللعبة أو اختراع المعادلات والمعدلات** أو معايير الترتيب أو قواعد الحروب.
7. **عدم حذف أي ملف أو وظيفة قبل فحص الاستخدام والاعتماديات** في `lib/` و`test/` و`supabase/`، وعدم إنشاء أنظمة مكررة (`_v2` / `_new` / `_copy`).
8. **عدم تغيير البيانات أو الصلاحيات بما يخالف القرارات المعتمدة**، وعدم تعديل `AGENTS.md` إلا بموافقة صريحة.

---

## 3. فلسفة التنفيذ: الحفاظ، التنظيف، منع الاختراع، وقابلية التوسع

### 3.1 منهجية التعامل مع الموجود قبل أي تعديل
قبل البدء في أي نظام ضمن أي مرحلة، يلتزم الوكيل بالخطوات الثلاث:
1. **فحص النظام الموجود** وفهم وظائفه واعتمادياته الفعلية (انظر [`.project/CHANGE_IMPACT_MAP.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/.project/CHANGE_IMPACT_MAP.md)).
2. **تصنيف الحالة بدقة:** ما يعمل بصورة سليمة (يُحفظ)، ما يحتوي على تكرار أو تعارض (يُوحد أو يُنظف تدريجياً)، ما هو ناقص (يُستكمل)، وما يحتاج تعديلاً مع توضيح السبب.
3. **الالتزام بالـ Doc-as-Code:** تحديث `FEATURES_MAP.md` / `DECISIONS_LOG.md` عند كل تغيير برمجي فعلي.

> **تنبيه تعارض مكتشف أثناء الفحص:** تشير `CURRENT_IMPLEMENTATION_REFERENCE.md` و`SYSTEM_FLOWS_AND_ARCHITECTURE.md` إلى بقاء `PlayerCoordinatorSharingService` لخدمة `coordinator_army_screen.dart`، بينما الفحص الفعلي لشجرة العمل يظهر أن `lib/coordinator/screens/coordinator_army_screen.dart` محذوف (`D` في Git) ولا توجد إشارات برمجية حالية لـ `PlayerCoordinatorSharingService` داخل `lib/` أو `test/`. يجب في المرحلة الأولى والثانية التحقق من عدم بقاء أي بقايا قاعدة بيانات أو مراجع يتيمة لهذا المسار وتحديث المرجع التوثيقي.

### 3.2 سياسة المعلومات غير المحددة ومنع الاختراع
- يُميّز بصرامة بين: `[Approved]` (معتمد)، `[Existing]` (موجود حالياً)، `[Open Decision]` (قرار مفتوح)، `[Proposed]` (مقترح)، و`[Future Expansion]` (توسع مستقبلي).
- إذا منع قرار مفتوح (`#1`–`#12` أو `OD-01`–`OD-06` أو `CF-01`–`CF-05`) إتمام وظيفة أساسية: **تتوقف الوظيفة المتأثرة عند حد القرار وتُوثق في سجل التقدم، وتُستكمل الأعمال المستقلة دون اختراع بدائل**.

### 3.3 متطلب قابلية التوسع المشترك
تُصمم الأنظمة في جميع المراحل لتقبل التوسع الآمن مستقبلاً دون إعادة بناء:
- **حقول اللاعب والميزات:** عبر سجل ميزات موحد (`feature_definitions`, `player_feature_values`) بدلاً من تعديل الجداول الأساسية لكل حقل جديد.
- **الحاسبات والمعدلات:** فصل محركات الحساب النقية عن مصادر البيانات ومعدلاتها وإصداراتها (`evolution_table_versions`, `player_rates`).
- **الحروب والقوالب:** دعم إضافة أنواع حروب جديدة (`WarCategory` / `war_feature_configs`) وقوالب إدخال/عرض/إحصائيات بأنواع حقول آمنة محددة فقط (`UnifiedFeatureSpec`)، مع **منع تام لتنفيذ SQL أو كود عشوائي من القوالب**.
- **الأدوار والصلاحيات ومعايير الترتيب:** فصل `Role` عن `Permission` (`Default Deny` + `Explicit Deny`)، وفصل الترتيب (`leaderboard_opt_in`) عن موافقة القراءة (`data_share_grants`).

---

## 4. خطة التنفيذ الشاملة على خمس مراحل

---

### المرحلة الأولى: البنية الأساسية والتنظيف والهندسة والتصميم المشترك

- **النتيجة التشغيلية الفعلية:** تطبيق Flutter Web يعمل فعلياً على الكمبيوتر (`localhost:PORT`) والهاتف عبر Wi-Fi (`<ACTUAL_LOCAL_IP>:PORT`) بهيكل هندسي نظيف، وهوية بصرية موحدة مطابقة للمعتمد، وتنقل تكيفي منفصل بين اللاعب (موبايل) والمنسق (كمبيوتر/هاتف)، دون كسر البيانات القائمة.
- **المهارات المطلوبة (`.agents/skills/`):** `flutter-architecture-and-state`, `ui-ux-design-system`, `arabic-rtl-and-responsive`, `testing-and-quality-gates`.
- **القرارات المفتوحة والتعارضات المؤثرة:**
  - `OD-03` (مواءمة `lib/theme.dart` و`pubspec.yaml` مع الهوية المعتمدة `#1746A2` و`IBM Plex Sans Arabic`).
  - `CF-05` (منع السحب الجانبي في `TabBarView`).
  - `OD-04` (توثيق حالة `MVP_IMPLEMENTATION_PLAN.md`).

#### النطاق التفصيلي والاعتماديات:
1. **مراجعة المعمارية وتنظيف التكرار والتعارضات:**
   - فحص طبقات `lib/` الـ 12 (`Screens`, `Widgets`, `Models`, `Services`, `Repositories`)؛ الإبقاء على ما يعمل بصورة سليمة (`StorageScopeResolver`, `BootstrapContextService`, `DecimalInputParser`).
   - فحص الملفات المحذوفة/اليتيمة في شجرة العمل (`lib/auctions/`, `coordinator_army_screen.dart`, `monster_energy_screen.dart`, `speedup_converter_screen.dart`) والتحقق من عدم وجود استيرادات مكسورة أو مراجع يتيمة في `lib/` أو `test/` قبل تثبيت التنظيف.
   - مراجعة الاتصال بـ Supabase (`ojvavmvpddswjbjxhjzh`) وFirebase Hosting (`firebase.json` -> `build/web`) وبنية الترحيلات الـ 39 في `supabase/migrations/` **للقراءة والتحقق فقط دون إتلاف بيانات أو تعديل ترحيلات قديمة**.
2. **توحيد الهوية البصرية والمكونات المشتركة (`OD-03` — يتطلب موافقة المالك على تطبيق التعديل البصري):**
   - تحديث `lib/theme.dart` و`pubspec.yaml` (تفعيل خط `IBM Plex Sans Arabic` مع `FontFeature.tabularFigures()`) وتطبيق الألوان المعتمدة: `#1746A2` (أزرق ملكي)، `#145DE0` (أزرق نشط)، `#F5F6F9` (خلفية)، `#FFFFFF` (بطاقات)، `#F1F3F7` (حقول)، `#172033` (نصوص وأرقام)، `#52607A` (تسميات)، ومنع الذهبي/الأصفر/الأخضر كلون هوية أو للأرقام، مع Compact UI.
3. **التنقل ومنع السحب الجانبي (`CF-05`) والاتجاه والتوقيت:**
   - إضافة `physics: const NeverScrollableScrollPhysics()` لجميع `TabBarView` المكتشفة (`coordinator_workspace_screen.dart`, `kingdom_owner_dashboard_screen.dart`, `owner_dashboard_screen.dart`, `backup_restore_screen.dart`, `war_management_screen.dart`).
   - فرض `RTL` افتراضياً مع عزل `LTR` للأرقام والمعرفات (`UID`, `Email`, التواريخ) وتوحيد العرض بتوقيت `GMT 24h` والخادم بـ `UTC`.
4. **أساس Responsive / Adaptive ومعالجة الحالات:**
   - تثبيت التخطيط التكيفي (`NavigationBar` للموبايل `< 768px` مقابل `NavigationRail` للكمبيوتر `>= 768px`) في `MainNavigationShell` و`CoordinatorWorkspaceScreen`.
   - توحيد مكونات حالات التحميل والفراغ والخطأ وانقطاع الاتصال، والالتزام الصارم بقاعدة `null != 0` (`D-12`) وحفظ مدخلات المستخدم عند فشل الحفظ.
- **الملفات المتوقع تأثرها:** `lib/theme.dart`, `pubspec.yaml`, `lib/main_navigation_shell.dart`, `lib/coordinator/screens/coordinator_workspace_screen.dart`, `lib/kingdom/screens/kingdom_owner_dashboard_screen.dart`, `lib/owner/screens/owner_dashboard_screen.dart`, `lib/profile/screens/backup_restore_screen.dart`, `lib/war/screens/war_management_screen.dart`, `lib/core/widgets/*`.
- **معايير الاكتمال والاختبارات المستهدفة:** `dart analyze` = 0 issues؛ نجاح اختبارات الواجهة والثيم والاتجاه و`null != 0`؛ وتشغيل فعلي للتطبيق على الكمبيوتر والهاتف وتوثيق الروابط الفعلية.

---

### المرحلة الثانية: المستخدمون والمملكة والمجموعات وبيانات اللاعبين والصلاحيات

- **النتيجة التشغيلية الفعلية:** نظام إداري موحد وقابل للتوسع لإدارة المملكة واللاعبين والمجموعات والصلاحيات والموافقات (`Consent & Sharing`) وحقول اللاعبين، يعمل فعلياً عبر الواجهة والخادم (`RLS` مفعّل) على الكمبيوتر والهاتف.
- **الاعتماديات:** يعتمد على أساس المرحلة الأولى (الطبقات، التوقيت، الهوية، ومعالجة `null != 0`).
- **المهارات المطلوبة (`.agents/skills/`):** `auth-rbac-and-rls-security`, `supabase-postgres-and-data`, `flutter-architecture-and-state`, `testing-and-quality-gates`.
- **القرارات المفتوحة والتعارضات المؤثرة:**
  - `#1` و`CF-01` (**مانع لتسمية وتفعيل الدور الخامس:** اختيار `Assistant Coordinator` أم `Kingdom Assistant` قبل فك عزله من `AuthGate._buildDeferredRoleScreen`).
  - `OD-01 / Q-34` (عمق حقول اللاعب في MVP: الأساسيات فقط أم كامل الأبطال والأختام والبطاقات).
  - `CF-03` (تأكيد `D-112` بتأجيل تعدد القلاع لـ Post-MVP أم تضمينه).
  - `CF-04` (تأكيد `D-124` بحصر الدعوات بـ `Owner` و`Kingdom Owner` دون `Coordinator`).
  - `#10` (أثر نقل اللاعب من مجموعة لأخرى على صلاحية المساعد).

#### النطاق التفصيلي:
1. **إدارة المملكة والأعضاء واللاعبين والمجموعات:**
   - مراجعة وتوحيد `ActiveKingdomService`, `KingdomApprovalService`, `KingdomOwnerDashboardScreen`, `OwnerDashboardScreen`, `GroupsAndCustomTablesService` (`coordinator_player_groups`, `coordinator_group_members`).
   - ضمان عزل `Owner` التام عن مخزون اللاعبين (`D-05`) وعزل كل مملكة بـ `kingdom_id`.
2. **نظام الأدوار والصلاحيات وتفعيل الدور الخامس (`CF-01`):**
   - فصل `Role` عن `Permission` وتطبيق `Default Deny` و`Explicit Deny` (`D-18`, `D-129`).
   - عند حسم القرار `#1`: تفعيل الدور الخامس في `AuthGate` وربطه بجدول `assistant_permissions` (الصلاحيات السبع، نطاق المجموعات والميزات، و`expires_at`) بحيث تظهر الأعمدة غير المصرح بها كـ `محجوب`. *(إن بقي `#1` معلقاً، يُجهز المسار البرمجي مع التوقف عند تسمية الواجهة وتوثيق ذلك)*.
3. **نظام المشاركة والموافقات (`Consent & Sharing`) وسجل التدقيق:**
   - توحيد مسار المشاركة عبر `UnifiedFeatureService` و`DataShareGrantsService` (`data_share_grants`, `data_share_requests`, `player_feature_privacy`, `permission_templates`) وإزالة أي بقايا مزدوجة.
   - التحقق من تفعيل `security_audit_log`, `coordinator_audit_logs`, `feature_permission_audit_log` للعمليات الحساسة (تغيير دور، منح/سحب موافقة، تعديل صلاحيات).
4. **حماية البيانات على مستوى قاعدة البيانات و`RLS`:**
   - مراجعة سياسات `RLS` على جداول الممالك، اللاعبين، المجموعات، والموافقات؛ إضافة ترحيلات Forward-only جديدة فقط إذا وُجدت فجوة أمان أو عزل.
5. **إدارة حقول اللاعب القابلة للتوسع وآليات الترتيب:**
   - تنظيم `PlayerProfileScreen` و`player_castles` مع قابلية إضافة حقول جديدة عبر `feature_definitions` / `player_feature_values` دون كسر الجداول.
   - فصل الترتيب (`leaderboard_opt_in`, `D-125`) عن موافقة القراءة؛ وتجهيز بنية الترتيب بحيث لا تُخترع معايير ترتيب غير معتمدة.
- **الملفات المتوقع تأثرها:** `lib/rbac/*`, `lib/kingdom/*`, `lib/owner/*`, `lib/features/*`, `lib/profile/screens/player_profile_screen.dart`, `lib/auth/widgets/auth_gate.dart` (لتوجيه الدور الخامس فقط دون بناء شاشة تسجيل الدخول), `supabase/migrations/` (Forward-only عند الحاجة فقط).
- **معايير الاكتمال والاختبارات المستهدفة:** `dart analyze` = 0 issues؛ اختبارات `RLS` وعزل الممالك، اختبارات `Explicit Deny` و`Consent & Sharing`، اختبارات صلاحيات المساعد وانتهاء `expires_at`، والتحقق التشغيلي على الكمبيوتر والهاتف.

---

### المرحلة الثالثة: بيانات اللعبة والحاسبات والمعدلات والقوالب

- **النتيجة التشغيلية الفعلية:** نظام متكامل لبيانات اللعبة (الموارد، الجيش، النيزك والتدريع، التسريعات، الخصائص)، الحاسبات النقية، المعدلات وإصداراتها، والقوالب الآمنة (الإدخال/العرض/الإحصائيات)، يعمل فعلياً دون تكرار منطق الأعمال.
- **الاعتماديات:** يعتمد على المرحلة الثانية (حقول اللاعب الموحدة، الصلاحيات، والموافقات).
- **المهارات المطلوبة (`.agents/skills/`):** `flutter-architecture-and-state`, `data-tables-and-custom-templates`, `supabase-postgres-and-data`, `testing-and-quality-gates`.
- **القرارات المفتوحة والتعارضات المؤثرة:**
  - `#2` (فئات صناديق الموارد: 4 فئات أم 7 فئات).
  - `#3` (قاعدة تقريب الكسور في توزيع 100% للموارد).
  - `#4` (سياسة سجل التسريعات والتصفير والتراجع).
  - `CF-02` (**معتمد للتنفيذ في المرحلة الثالثة فقط — لا يُنفذ في المرحلة الثانية:** اعتماد تقريب المسيرة `floor`) و`#5` (معيار الخطة المثلى في الوضع العكسي).
  - **تعديلات الموارد والصناديق المعتمدة للتنفيذ في المرحلة الثالثة فقط:** `1 حديد = 6 قمح/خشب`، `1 فضة = 24 قمح/خشب = 4 حديد`، وتوحيد الوحدات.
  - `#7` (صلاحية «أسرع معدل في المملكة» وتأكيد قراءة فقط لـ «سحب الأرصدة»).
  - `#11` (أثر تحديث `Owner` لجداول التطوير الأساسية على التقارير السابقة).
  - `OD-05` (اعتماد حقل `Date/Time` في القوالب المخصصة) و`OD-06` (توافق البيانات التاريخية مع `schema_version`).

#### النطاق التفصيلي:
1. **أنظمة بيانات اللعبة ونماذج الإدخال والعرض:**
   - استكمال ومراجعة أقسام اللاعب: الموارد الـ 7 (`PlayerResourcesSection`, `SafeUnsafeBoxesPanel`)، الجيش (`PlayerArmySection`)، التسريعات الـ 5 (`PlayerSpeedupsSection`, `SpeedupConsumptionRepository`)، الخصائص (`player_attributes`)، ومواعيد السوبر (`SuperAbilityTimerWidget`).
   - **الحفاظ الصارم على فصل «النيزك والتدريع» (`PendingArmorService` + `pending_armor_conversions`) عن نموذج الجيش الفعلي:** خصم النيزك والتسريعات عند الطلب المعلق، ونقل `Super12 -> Armored` عند الاعتماد الصريح فقط، ومنع تدريب `armored` (`TrainingCalculatorEngine.assertTrainableTier`).
2. **الحاسبات النقية (فصل كامل عن الواجهة ومصدر البيانات):**
   - مراجعة وتوحيد المحركات في `lib/calculators/*_engine.dart`: التدريب (`TrainingCalculatorEngine`)، العلاج وعنق الزجاجة (`HealingCalculatorEngine`)، ساعات المسيرة المباشر والعكسي دون إحداثيات (`MarchSpeedupCalculatorEngine`)، التطوير وتيتان 300 (`EvolutionCalculationService`)، والتسريعات (`SpeedupConverterEngine`).
   - التأكد من عمل زر «سحب الأرصدة» كقراءة فقط، وحفظ سجل الحاسبات محلياً (حد 50). *(تتوقف نقطة الخطة المثلى `#5` وتقريب `CF-02` على قرار المالك دون اختراع)*.
3. **المعدلات والمعادلات وإدارة إصداراتها:**
   - فصل `player_rates` و`evolution_tables` / `evolution_table_versions` (`vN`) عن الواجهات؛ وعزل مسودات `Owner` عن النسخ المنشورة.
4. **قوالب الإدخال والعرض والإحصائيات الآمنة:**
   - مراجعة `DynamicWarTablesService` و`DynamicTableDesignerScreen` و`stat_templates`؛ فرض دورة `draft -> preview -> published -> archived` و`schema_version`.
   - التحقق من حصر الحقول بالأنواع الآمنة (`UnifiedFeatureSpec`) ومنع أي SQL أو كود عشوائي، وتطبيق 12-point Tables Impact Checklist من `.project/CHANGE_IMPACT_MAP.md`.
- **الملفات المتوقع تأثرها:** `lib/profile/*`, `lib/calculators/*`, `lib/evolution/*`, `lib/features/services/dynamic_war_tables_service.dart`, `lib/coordinator/screens/dynamic_table_designer_screen.dart`.
- **معايير الاكتمال والاختبارات المستهدفة:** `dart analyze` = 0 issues؛ اختبارات دقة الحاسبات والحالات الحدية (النيزك، منع تدريب `armored`، `null != 0`)، اختبارات القوالب الآمنة ورفض الأنواع غير المصرحة، والتحقق على الكمبيوتر والهاتف.

---

### المرحلة الرابعة: الحروب ولوحات المنسق وإحصائيات المملكة

- **النتيجة التشغيلية الفعلية:** نظام حروب وعمليات وإحصائيات متكامل يعمل فعلياً، مع **تجربة منسق متمايزة ومخصصة على الكمبيوتر** (جداول واسعة ومقارنات) **وعلى الهاتف** (بطاقات وأولويات وإجراءات لمس)، و**واجهة لاعب Mobile-First** متطابقة البيانات والصلاحيات.
- **الاعتماديات:** يعتمد على المراحل 1–3 (البنية التحتية، الصلاحيات/المجموعات/الموافقات، البيانات والحاسبات والقوالب).
- **المهارات المطلوبة (`.agents/skills/`):** `war-operations-and-coordinator-ux`, `data-tables-and-custom-templates`, `arabic-rtl-and-responsive`, `performance-and-operations`, `testing-and-quality-gates`.
- **القرارات المفتوحة والتعارضات المؤثرة:**
  - `OD-02 / Q-36` (**مهم لتسوية الحرب:** آلية اعتماد الاستهلاك الفعلي ومنع التكرار في `war_settlements`).
  - `#6` (تفاصيل السيطرة التراكمية في حرب الـ 12 ساعة — مؤجل لحين توفر قواعد اللعبة).
  - `#8` (التعديلات المتزامنة: القفل التفاؤلي `version` مع تنبيه تعارض).
  - `#9 / OP-07` (أثر سحب موافقة اللاعب أثناء حرب جارية على الأرشيف).
  - `#12` (السلوك عند Offline في الحروب: `Sync Queue` أم اشتراط الاتصال المباشر).

#### النطاق التفصيلي:
1. **إنشاء وإدارة الحروب وقابلية إضافة أنواع حروب جديدة:**
   - مراجعة وتوحيد `OfflineFirstWarRepository`, `LocalWarRepository`, `UnifiedWarService`, `KingdomWarMvpService`, `WarManagementScreen`.
   - حصر إنشاء الحرب بـ `Coordinator` مع التحقق من الدور عبر الجلسة (`resolveAuthoritativeWarRole`, `D-114`)، ودعم قابلية التوسع لأنواع حروب جديدة عبر `WarCategory` و`war_feature_configs` دون كسر حرب الممالك في MVP (`D-123`).
2. **مراحل الحرب ومتطلباتها:**
   - استكمال دورة الحياة (`draft -> setup -> preview -> approved -> published -> entry -> review -> close_intervals -> finish -> settlement -> archived`) مع `baselineSnapshot` (`D-37`)، توقيت الخادم `UTC` / عرض `GMT 24h`، وقاعدة التوريث (`D-38`: `inherited` دون تصفير).
   - استقلالية لقطات الحروب عن المخزون الدائم للاعب (`D-36`)، وتنفيذ قفل التسوية الأحادي (`war_settlements`) وفق قرار `OD-02 / Q-36` عند اعتماده.
3. **لوحة متابعة الحرب وإحصائيات المملكة والمقارنات والتقارير:**
   - مراجعة `WarStatsEngine`, `TemporalAnalysisEngine`, `FeatureStatisticsSheet`, `PlayerFeatureComparisonDialog`, `CoordinatorDataRequestsPanel`, `WarMarchCountdownWidget`, وتتبّع الخصوم (`war_opponents_directory`, `war_opponent_entries`).
   - التمييز الصارم بين الإحصائيات الدقيقة (المعتمدة) والتقديرية، ودعم البحث والفرز والتصفية مع الحفاظ على دقة المجاميع (`null != 0`) وإخفاء غير المصرح به (`محجوب`).
   - الربط الحي لترتيب درع الحماية ومضاد التجسس لجميع أعضاء المملكة عبر الخادم (بدل الاكتفاء بالسجل المحلي في المرحلة 2).
4. **واجهات المنسق المتمايزة (Desktop vs Mobile) وواجهة اللاعب:**
   - **واجهة المنسق على الكمبيوتر (`>= 768px`):** جداول واسعة متعددة الأعمدة، تثبيت الرؤوس وعمود اللاعب، مقارنات جنباً إلى جنب، إحصائيات وفلاتر متقدمة، وإجراءات مراجعة سريعة.
   - **واجهة المنسق على الهاتف (`< 768px`):** **تجربة مستقلة وليست تصغيراً للكمبيوتر** — لوحة ملخصات وأولويات سريعة، بطاقات وصفوف مضغوطة تعرض أهم 2–3 مؤشرات فقط، تفاصيل تدريجية عند الطلب (`BottomSheet`)، وإجراءات مراجعة وإدخال بالنيابة مناسبة للمس (`>= 44x44px`).
   - **واجهة اللاعب (`PlayerWarView`):** تجربة Mobile-First لإدخال الفترات والرد على طلبات البيانات الثلاثة مع وحدة كاملة للبيانات والصلاحيات بين الأجهزة.
- **الملفات المتوقع تأثرها:** `lib/war/*`, `lib/coordinator/*`, `lib/features/widgets/*`, `supabase/migrations/` (Forward-only عند الحاجة فقط).
- **معايير الاكتمال والاختبارات المستهدفة:** `dart analyze` = 0 issues؛ اختبارات دورة حياة الحرب، القفل التفاؤلي (`version`) و`idempotencyKey`، التوريث (`inherited`)، دقة `WarStatsEngine`، وفصل عرض الكمبيوتر عن الهاتف فعلياً.

---

### المرحلة الخامسة: التكامل والاختبارات الشاملة والمصادقة وتسجيل الدخول

- **النتيجة التشغيلية الفعلية:** مشروع متكامل ومختبر بالكامل ومهيأ للمصادقة والإطلاق وفق القرارات المعتمدة، مع ربط Supabase Auth و`RLS` وحماية جميع المسارات والتحقق الفعلي على الكمبيوتر والهاتف.
- **الاعتماديات:** يعتمد على اكتمال واعتماد المراحل 1–4.
- **المهارات المطلوبة (`.agents/skills/`):** `auth-rbac-and-rls-security`, `performance-and-operations`, `testing-and-quality-gates`, `supabase-postgres-and-data`.

#### النطاق التفصيلي (بالترتيب الإلزامي التالي):
1. **أولاً — التكامل الشامل وتحسين الأداء:**
   - ربط جميع الأنظمة (الملف الشخصي، النيزك، الحاسبات، المجموعات، القوالب، الموافقات، الحروب، الإحصائيات، الإشعارات، وسجلات التدقيق) ومعالجة أي تعارضات أو بقايا متبقية.
   - مراجعة الأداء مع البيانات الكثيفة (`BootstrapContextService`, `Pagination / Virtualization` للجداول، تقليص استدعاءات البدء) ومراجعة تجربتي الكمبيوتر والهاتف.
2. **ثانياً — الاختبارات الشاملة (End-to-End & Quality Gates 1–30):**
   - تنفيذ مصفوفة اختبارات كاملة تغطي: التكامل بين الأنظمة، الصلاحيات وعزل الممالك و`RLS` على الخادم، صحة الحسابات والمحركات النقية، قابلية التوسع للقوالب والحقول، الأداء مع عشرات/مئات اللاعبين، والسيناريوهات التشغيلية الفعلية على الكمبيوتر والهاتف.
3. **ثالثاً — المصادقة وتسجيل الدخول (في نهاية المرحلة الخامسة فقط):**
   - مراجعة وتفعيل `SupabaseAuthScreen`, `SupabaseAuthService`, `AccountManagerService`, `AccountSwitcherDialog`, `SessionLifecycleService`, `LoginRateLimiterService`, `HierarchicalInviteService`, و`AuthGate`.
   - ربط Supabase Auth: تسجيل الدخول، إنشاء الحساب + الدعوات المشفرة (`register-with-invitation` / `accept-invitation`) إن كان معتمداً، حظر البريد الوهمي (`D-61`)، تجديد الجلسة كل 12 ساعة (`D-60`)، استعادة الحساب برابط مشفر (`D-10`, `D-42`)، ربط المستخدم بملفه ودوره ومملكته، حماية جميع المسارات (`AuthGate`)، والتحقق النهائي من التكامل مع `RLS`.
- **الملفات المتوقع تأثرها:** `lib/auth/*`, `lib/core/services/session_lifecycle_service.dart`, `lib/core/services/bootstrap_context_service.dart`, `test/*`.
- **معايير الاكتمال:** اجتياز جميع بوابات الجودة الـ 30 في `.project/QUALITY_GATES.md`، `dart analyze` = 0 issues، نجاح كامل حزمة `flutter test`، وتقرير تحقق فعلي على الكمبيوتر والهاتف.

---

## 5. سياسة الأمان وبيئة التطوير المحلية خلال المراحل 1–4 (قبل شاشة الدخول)

> **شرط أمني إلزامي:** تأجيل شاشة تسجيل الدخول إلى نهاية المرحلة الخامسة **لا يعني أبداً** تأجيل حماية البيانات أو تعطيل `RLS`.

1. **منع تعطيل `RLS` أو إنشاء تجاوز مفتوح:** تبقى جميع سياسات `RLS` و`Default Deny` مفعّلة بالكامل في قاعدة البيانات طوال المراحل 1–4. يُمنع إضافة أي سياسة `USING (true)` أو مفتاح `service_role` داخل تطبيق Flutter.
2. **بيئة التطوير والاختبار المحلية الآمنة:**
   - تُستخدم بيئة Supabase محلية (`supabase start`) أو مشروع Supabase تطويري معزول تماماً عن بيانات الإنتاج الحقيقية (بيانات اختبارية اصطناعية فقط، بدون كشف أي بيانات لاعبين حقيقيين).
   - أثناء المراحل 1–4، يتم اختبار الأدوار الخمسة (`Owner`, `Kingdom Owner`, `Coordinator`, `Assistant`, `Player`) عبر **حسابات اختبارية معزولة** مسجلة مسبقاً في بيئة التطوير عبر Supabase Auth (تُحفظ بيانات دخولها الاختبارية في `.env.local` المستبعد من Git وGoogle Drive، وليس في الكود المصدري)، أو عبر مبدّل سياق تطويري محصور بـ `kDebugMode` يسجل الدخول فعلياً بتوكن JWT حقيقي لكل دور اختباري بحيث يمر كل طلب عبر `RLS` و`auth.uid()` الحقيقي.
   - تُحذف أو تُعطل أي أداة تبديل تطويري في وضع Release، وتُستبدل بالكامل بشاشة تسجيل الدخول الرسمية في المرحلة الخامسة.

---

## 6. البوابات الأربع الإلزامية في نهاية كل مرحلة

لا تُغلق أي مرحلة من المراحل الخمس إلا بعد استيفاء البوابات الأربع التالية وتوثيق أدلتها:

### 6.1 بوابة التسليم والتشغيل (Delivery & Run Gate)
لا يكفي إنشاء الملفات أو اجتياز `dart analyze`؛ يجب في نهاية كل مرحلة:
1. وجود تطبيق يعمل فعلياً وتدفقات قابلة للتجربة ضمن نطاق المرحلة.
2. **رابط تشغيل الكمبيوتر محلياً:** مثل `http://localhost:PORT` مع التحقق الفعلي من عمل الخادم (مثل `flutter run -d web-server --web-port=PORT --web-hostname=0.0.0.0` أو خادم معاينة `build/web`).
3. **رابط تشغيل الهاتف عبر Wi-Fi:** مثل `http://<ACTUAL_LOCAL_IP>:PORT` بالاستماع على `0.0.0.0` مع توضيح أي قاعدة جدار ناري لازمة على Windows (مثل السماح للمنفذ `PORT` في Windows Defender Firewall على شبكة Private). **يُمنع كتابة رابط تخميني**؛ يجب قراءة عنوان IPv4 الفعلي من الجهاز والتحقق من الوصول إليه.
4. **تقرير التحقق:** ما الذي يعمل فعلياً، ما الذي اختُبر على الكمبيوتر والهاتف، وأي أخطاء متبقية.

### 6.2 بوابة الاستمرارية بين المحادثات (Continuity Gate)
في نهاية كل مرحلة وقبل التوقف، يلتزم الوكيل بـ:
1. تحديث **سجل تقدم المراحل (القسم 8 أدناه)** داخل `IMPLEMENTATION_PLAN.md`.
2. تسجيل الملفات والأنظمة التي تغيرت وسبب كل تغيير.
3. تسجيل الاختبارات التي نجحت والتي فشلت بالأدلة الفعلية.
4. توثيق القرارات المفتوحة والمشكلات التي تحتاج موافقة المالك.
5. تحديد ما أصبح جاهزاً للمرحلة التالية، وما يجب ألا يُعاد تنفيذه في المحادثة الجديدة.
6. التأكد من أن تشغيل المشروع لا يعتمد على ملفات مؤقتة أو خطوات غير موثقة، وتقديم أوامر التشغيل والروابط الفعلية.

### 6.3 بوابة مزامنة Google Drive (Drive Sync Gate)
- **نتيجة الفحص المحلي الحالي (2026-12-25):**
  - برنامج `GoogleDriveFS.exe` يعمل محلياً ويوفر محرك `G:\My Drive\`.
  - مجلد المشروع النشط ومصدر العمل الأساسي هو **`c:\Users\DELL\Desktop\انتقام جديد`** (وهو مستودع Git الفعلي والمحدّث بتاريخ `2026-12-25` ويضم `.agents/` و`.project/` و`docs/product/`).
  - يوجد على Google Drive مجلد باسم **`G:\My Drive\انتقام جديد - Gemini Readable`** آخر تعديل لملفاته بتاريخ `2026-12-04` (نسخة أقدم منفصلة، ولا توجد جذور مزامنة مرآتية `Mirror` لمجلد سطح المكتب في `root_preference_sqlite.db`).
- **قواعد المزامنة الآمنة لجميع المراحل:**
  1. **مصدر العمل الأساسي:** العمل البرمجي وGit يتمان حصراً داخل `c:\Users\DELL\Desktop\انتقام جديد`. عند تحديث الوثائق للنسخة السحابية في `G:\My Drive\انتقام جديد - Gemini Readable` (يدوياً أو بموافقة المالك)، يجب التأكد من اكتمال حالة المزامنة في Google Drive قبل إغلاق الجلسة.
  2. **مزامنة الوثائق بعد كل مرحلة:** إبقاء `IMPLEMENTATION_PLAN.md` وسجل التقدم وفهارس `.project/` و`docs/product/` متطابقة بين النسخة المحلية ونسخة Drive لتجنب تعارض النسخ بين المحادثات.
  3. **الاستثناءات الإلزامية:** يُمنع مزامنة الأسرار وملفات الاعتماد والمفاتيح (`.env`, `.env.*`)، واستبعاد ملفات البناء والكاش (`build/`, `.dart_tool/`, `.gradle/`, `node_modules/`), و**يُمنع مزامنة مجلد `.git/` عبر Google Drive كبديل عن Git**، ويُحظر تشغيل قاعدة بيانات حية داخل مجلد مزامنة Drive.
  4. **منع التدمير التلقائي:** يُمنع حذف الملفات أو استبدال النسخ المتعارضة تلقائياً؛ أي تعارض يُعرض على المالك.

### 6.4 بوابة القبول وتصنيف الاقتراحات (Acceptance & Suggestions Gate)
- **لا تُغلق المرحلة ولا ينتقل الوكيل إلى المرحلة التالية تلقائياً**؛ الموافقة النهائية لصاحب المشروع فقط.
- أي ملاحظة أو اقتراح يقدمه الوكيل في نهاية أي مرحلة يجب تصنيفه إلزامياً ضمن إحدى الفئات الخمس فقط (ولا يُنفّذ أي اقتراح دون موافقة):
  1. **مانع حقيقي:** خطأ يمنع تنفيذ المرحلة بأمان أو صحة.
  2. **نقص مهم:** وظيفة معتمدة لا يمكن اعتبار المرحلة مكتملة دونها.
  3. **تحسين اختياري:** يمكن تأجيله دون تعطيل العمل.
  4. **قرار منتج:** يحتاج موافقة صاحب المشروع قبل تنفيذه.
  5. **توسع مستقبلي:** يُسجل ولا يُنفذ ضمن النطاق الحالي.

---

## 7. قالب رسالة التشغيل القصيرة الموحّدة لكل محادثة جديدة

انسخ القالب التالي في بداية كل محادثة جديدة لتنفيذ المرحلة المطلوبة:

```text
المهمة: تنفيذ [المرحلة X: اسم المرحلة] من مشروع «انتقام السلاطين — انتقام جديد».
المرجع الإلزامي: اقرأ أولاً `docs/product/IMPLEMENTATION_PLAN.md` (خصوصاً قسم المرحلة X وسجل التقدم والقرارات المفتوحة وقواعد الحماية والبوابات الأربع)، واتبع `.agents/rules/task-dispatcher.md` و`.project/SPEC_INDEX.md` لتحميل المهارات المطلوبة للمرحلة فقط.
القيود: حافظ على المشروع القائم، لا تعيد بناءه، لا تخترع قواعد غير معتمدة، التزم بسياسة الأمان المحلية قبل المرحلة 5، ولا تنتقل للمرحلة التالية تلقائياً.
المطلوب عند الانتهاء: استيفاء بوابات التسليم والتشغيل (روابط localhost وIP الفعلي للكمبيوتر والهاتف)، الاستمرارية (تحديث سجل التقدم في IMPLEMENTATION_PLAN.md)، مزامنة Drive، وتصنيف أي ملاحظات وفق الفئات الخمس.
```

---

## 8. سجل تقدم المراحل (Progress Log)

| المرحلة | الحالة | تاريخ البدء | تاريخ الإغلاق / الموافقة | رابط الكمبيوتر والهاتف الفعلي | ملخص ما أُنجز والملفات المتأثرة | القرارات المفتوحة / الملاحظات المرحلة |
| :--- | :---: | :---: | :---: | :--- | :--- | :--- |
| **المرحلة 1:** البنية الأساسية والتنظيف والهندسة والتصميم المشترك | `Awaiting Owner Approval` | `2026-12-25` | بانتظار موافقة المالك | الكمبيوتر: `http://localhost:8085` \| الهاتف (Wi-Fi): `http://192.168.1.6:8085` | تطبيق `OD-03` (`lib/theme.dart`, `web/index.html`, `pubspec.yaml`), `OD-04` (`AI_RULES.md`, `PROJECT_SPEC.md`, `ARCHITECTURE.md`, `FEATURES_MAP.md`, `README.md`, `.project/*`), `CF-05` (`NeverScrollableScrollPhysics` في 5 شاشات `TabBarView`), استبعاد `archive_backup_20261205/**` في `analysis_options.yaml`, وإضافة `test/phase1_theme_and_tabs_verification_test.dart`. الاجتياز: `dart analyze` = `0 issues`, و`27/27` اختباراً مستهدفاً, وبناء `flutter build web --no-tree-shake-icons` + مزامنة Drive نظيفة. | جاهز للمرحلة 2 عند اعتماد المالك (لا يُعاد تنفيذ `OD-03`/`OD-04`/`CF-05`). المتبقي للمرحلة 2: حسم `#1`/`CF-01` لتسمية وتفعيل الدور الخامس، وتنظيف أي بقايا قاعدة بيانات/مراجع قديمة لـ `PlayerCoordinatorSharingService`. |
| **المرحلة 2:** المستخدمون والمملكة والمجموعات وبيانات اللاعبين والصلاحيات | `Completed with Constraints` | `2026-12-25` | بانتظار موافقة المالك | الكمبيوتر: `http://localhost:8085` \| الهاتف (Wi-Fi): `http://192.168.1.6:8085` | إغلاق نقاط التحقق الأربع: `internal_player_id` وقيد `uq_profiles_in_game_uid` + تزامن `claim_game_uid`، إضافة `assistant`/`assistant_coordinator` إلى `operationalInviteRoles`، تزامن استهلاك الدعوات والإلغاء/الانتهاء، عزل `Owner` عن `PlayerProfileScreen` وRLS، قفل موافقة الحرب (`#9`/`OP-07`)، وموثوقية مصدر الدروع المحلي. القيد: ربط ترتيب الدروع الحي لكل أعضاء المملكة مرحّل للمرحلة 4، واختبار RLS الحي على Supabase Live محظور وفق سياسة الحماية. | مغلقة بتحقق محلي 100% (`phase2_closure_verification_test.dart`, `phase2_users_kingdom_profile_verification_test.dart`, `phase2_player_experience_and_sharing_test.dart`, `rbac_and_audit_test.dart`). |
| **المرحلة 3:** بيانات اللعبة والحاسبات والمعدلات والقوالب | `Awaiting Owner Approval` | `2026-12-25` | بانتظار موافقة المالك | الكمبيوتر: `http://localhost:8085` \| الهاتف (Wi-Fi): `http://192.168.1.6:8085` | تطبيق `CF-02` (`floor` في المسيرة المباشرة والعكسية)، نظام الموارد (الشريط العلوي حد 2 مليار + الحقيبة، Snapshot ومقارنة سجلين، توحيد الوحدة + مسح الأرقام، `null != 0`)، الصناديق (إزالة `25%` الثابتة، توزيع 100%، تحويل `1 حديد = 6 قمح/خشب`, `1 فضة = 24 قمح/خشب = 4 حديد`), فئات الحقيبة الـ 22 الاختيارية (`PlayerInventoryCatalog`) مع `50 دمعة = 1 قطرة ممالك` و`1 Super VIP = 3 VIP`، المارد القديم `1–350` والجديد `1–450` مع `ماكس`، بطاقات قابلة للطي، وجداول الخبراء وبنية ربط المخزون بتكاليف التطوير والبارك (`tableVersion`). | التفاصيل غير المحسومة (أسماء الأبطال، محتويات الصناديق الدقيقة، تكاليف مستويات التوقف والبارك) معلّقة دون اختراع قيم افتراضية. بانتظار المراجعة قبل المرحلة 4. |
| **المرحلة 4:** الحروب ولوحات المنسق وإحصائيات المملكة | `Completed with Constraints` | `2026-12-25` | بانتظار موافقة المالك | الكمبيوتر: `http://localhost:8085` \| الهاتف (Wi-Fi): `http://192.168.1.6:8085` | ربط بيانات اللاعب بالمرحلة 3 (`captureBaselineFromProfileRepository`)، تقييم أساليب الاستهلاك الثلاثة (`evaluateConsumptionMode` مع تعليق النمط المختلط دون اختراع معادلة)، الربط الحي لترتيب الدروع ومضاد التجسس (`KingdomProtectionRankingService` + `KingdomProtectionRankingPanel`)، السوبر (1س/16س) والخاصيات الـ 15 (`5/5/5` + تجدد `00:00 GMT` + Idempotency)، منع تكرار عداد مسيرة الخصم وسجل تعديلات المدة (`WarMarchAuditEntry`)، فصل واجهة المنسق (`DataTable` للكمبيوتر `>=768px` مقابل بطاقات الأولوية و`BottomSheet` للهاتف `<768px`)، منحنى تغير الجيش، وملاحظات/اعتراضات ما بعد الحرب (`PostWarFeedbackService`/`Panel`) + هجرة أمامية `20261225000002`. | القيود: `OD-02 (Q-36)`, `#6`, `#9 (OP-07)`, `#12`, و`OD-07` (النمط المختلط والاستخدام الجزئي للسوبر)؛ واختبار RLS الحي على Supabase Live محظور وفق سياسة الحماية. |
| **المرحلة 5:** التكامل والاختبارات الشاملة والمصادقة وتسجيل الدخول | `Awaiting Owner Approval` | `2026-12-25` | بانتظار موافقة المالك | الكمبيوتر: `http://localhost:8085` \| الهاتف (Wi-Fi): `http://192.168.1.6:8085` | إغلاق نواقص المرحلة 5 وتثبيت الأساس المعماري التكميلي: هجرة `20261225000003` + دليل `verify_phase2_4_5_staging.sql`، تفعيل التقييد التدريجي من الخادم، عزل `LOCAL_DEV_PREVIEW`، إصلاح حصة `assistant_coordinator` وتحديث الاختبارات، وتثبيت `SafePlayerFieldType`/`InventoryFieldSpec` و`PlayerDataAuditService` و`EvolutionPlayerBindingSpec`. `dart analyze` = 0 issues، بناء إنتاج نظيف مفحوص أمنياً، ومزامنة Drive (`SENSITIVE_FILES_COUNT=0`). | بانتظار موافقة المالك قبل أي `Live Migration` أو `Git Push` أو `Firebase Deploy`. القيود المتبقية: `OD-02`, `#9`, `#12`, `OD-07`، وتأجيل `Kingdom Assistant` والحروب متعددة الممالك والسوق ومحتوى الخبراء/التكاليف التفصيلية لما بعد MVP. |

---

## 9. خطة الاستكمال وإعادة الهيكلة الموحدة (ما بعد المراجعة الميدانية 2026-12-26 — 4 مراحل)

> **المرجع التفصيلي:** [`UNIFIED_MASTER_REQUIREMENTS_AND_AUDIT_2026-12-26.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/UNIFIED_MASTER_REQUIREMENTS_AND_AUDIT_2026-12-26.md)
> **الحالة:** بانتظار اعتماد صاحب المشروع قبل بدء التنفيذ (لا يُعاد تنفيذ Group 1 أو Group 2 من الصفر؛ يُبنى على ما تم إنجازه في `551c9c4`).

| المرحلة | النطاق الأساسي | الاعتماديات | المهارات المطلوبة |
| :--- | :--- | :--- | :--- |
| **المرحلة 1:** تنظيف المنتج والبنية والتصميم المشترك | `Completed` (`5c4b56b`) — `689/689` اختباراً، `dart analyze: 0`، وCI `52010156819` ناجح. | — | `ui-ux-design-system`, `arabic-rtl-and-responsive`, `flutter-architecture-and-state`, `testing-and-quality-gates` |
| **المرحلة 2:** اللاعب والحاسبات والتطوير والمشاهير (`2A..2E`) | `Completed` (`92a4da9`) — `700/700` اختباراً، `dart analyze: 0`، وCI `52016574798` ناجح. | — | `flutter-architecture-and-state`, `data-tables-and-custom-templates`, `ui-ux-design-system`, `testing-and-quality-gates` |
| **المرحلة 3A:** تكامل اللاعب، الترتيب الموحد، التطور الشخصي، وإدارة المملكة خارج الحروب | `Completed (Pending Visual Browser Review)` — ربط سجل التدقيق بالملف الشخصي، `PersonalProgressEngine/Screen`، `UnifiedLeaderboardService/Screen` بـ 3 مستويات خصوصية، صيغة `99,999×` للتسريعات، `KingdomStatisticsEngine/StatsTablesScreen` والمجموعات المستمرة، وهجرة تصحيح RLS `20261227000001`. | تعتمد على المرحلة 2 | `war-operations-and-coordinator-ux`, `data-tables-and-custom-templates`, `arabic-rtl-and-responsive`, `auth-rbac-and-rls-security`, `testing-and-quality-gates` |
| **المرحلة 3B:** الحروب، جداول الخصم، المقارنات الحربية، المسيرات، السوبر، والخاصيات والتسوية | `Completed (DEMO Verified; Staging Pending Phase 4)` — إغلاق ثغرات RLS في `20261227000002`، تسريعات مقيدة وصناديق تطوير اختيارية، `DENSE_RANK` للترتيب، مركز عمليات الحرب (`WarOperationsHubService` للمسيرات والسوبر والخاصيات والتعزيزات والمسودات والخصوم والتعليمات والتسوية الذرية `D-3B-01`)، و`UnifiedReferenceCatalogScreen` للأسلحة والبطاقات ومصادر القوة (`D-3B-05/06`). | تعتمد على المرحلة 3A | `war-operations-and-coordinator-ux`, `data-tables-and-custom-templates`, `auth-rbac-and-rls-security`, `testing-and-quality-gates` |
| **المرحلة 3C:** الإغلاق الوظيفي، الترابط المعماري، وتجربة المستخدم الكاملة (`3C-1..3C-4`) | `Completed (DEMO Verified)` — هيكلة `تطوير القلعة` (`1. جداول التطوير` + `2. معلومات التطوير` وربط `UnifiedReferenceCatalogScreen`)، ربط `ResourceBoxEngine` و`MultiRatePoolSheet` (`MultiRatePoolEngine`) في شاشات الصناديق والتدريب والعلاج، تخصيص المشاركة (`participating = total - keptOutside` دون كشف الإجمالي الخاص)، إلغاء قفل فترات الإدخال المقيدة + زر `تأكيد عدم تغير البيانات`، الاستعلام الزمني وتوقعات الاستهلاك (`WarTemporalAnalyticsEngine` و`WarOpsAndTemporalSheet`)، سجل البحث المعزول لكل حساب (`InternalSmartSearchService`)، وتحديث `firebase.json` لمنع تخزين ملفات التشغيل المؤقت. | تعتمد على المرحلة 3B | `war-operations-and-coordinator-ux`, `data-tables-and-custom-templates`, `ui-ux-design-system`, `testing-and-quality-gates` |
| **المرحلة 4: التكامل والأمان والإطلاق التجريبي (Staging)** | تفعيل `Supabase Auth` الحقيقي (فصل Demo Mode)، الربط السحابي الكامل، اختبار `RLS` وعزل المملكتين والأدوار الخمسة على Staging، التزامن، Rate Limiting، اختبارات الأداء والحمل، `End-to-End`، واختبار Safari. (لا نشر Production دون موافقة منفصلة). | تعتمد على اكتمال المراحل 1–3 | `auth-rbac-and-rls-security`, `supabase-postgres-and-data`, `performance-and-operations`, `testing-and-quality-gates` |


## 3D-1: continuous war updates and scoped balance observations
27 ديسمبر 2026. تحديث مستمر بحرب مفتوحة وحفظ التاريخ. اختبارات الحرب الأربعة 44 ناجحة. ربط الأرصدة المكتملة بالحصة وتأكيد عدم التغير بالإحصاء محليًا. متبقٍ اعتماد المسودات والتعليمات والتسوية وربط سجل الاستهلاك المؤكد واختبار العزل الخادمي. الاستئناف من المخزون والحاسبات.


## 3D-2: use saved rates and actual stock for shared budgets
نجح 75 اختبارًا للحاسبات والصناديق. أزيلت القيم المصطنعة وأصبح توزيع العلاج مرتبطًا بسياق القالب. المتبقي توحيد مراجع المعدل وخصم البرك وترتيب المصادر واستمرار العملية بعد إعادة التشغيل والتحقق من التدريع. الاستئناف من المحتوى والبحث.


## 3D-3: publish dynamic reference categories and connect scoped search history
نجح 38 اختبارًا للبحث والأدوار والمراجع. الفئات المحلية تنشأ مع العنصر، وتُعرض الإصدارات الحالية في البحث بعد إعادة جلب المنشور. تبقى مزامنة المحتوى وManifest وDelta وتغطية دورة النشر الكاملة. الاستئناف من الجداول والتصميم.
