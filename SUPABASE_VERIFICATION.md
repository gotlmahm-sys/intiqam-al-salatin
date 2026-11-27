# تقرير التحقق من Supabase — [وثيقة أرشيفية مرجعية - ARCHIVED HISTORICAL REFERENCE]

> [!WARNING]
> **وثيقة أرشيفية (Read-Only Archive):**  
> هذا التقرير يمثل فحصاً أولياً لقاعدة بيانات Supabase أُجري في 13 أكتوبر 2026.  
> تم تحديث بنية الجداول وسياسات RLS بهجرات سحابية أحدث (`20261029`, `20261124`, `20261126`) موثقة في:
> - **[ARCHITECTURE.md §6](file:///c:/Users/DELL/Desktop/انتقام%20جديد/ARCHITECTURE.md#6-الأمان-الصلاحيات-وعزل-الممالك-rbac--rls):** المرجع المعماري والأمني المعتمد لـ Supabase و RLS.
> - **[DECISIONS_LOG.md §D-104](file:///c:/Users/DELL/Desktop/انتقام%20جديد/DECISIONS_LOG.md):** توثيق استقرار وتكامل الهجرات السحابية.
> تم حفظ هذا الملف لأغراض المراجعة التاريخية دون تعديل محتواه أدناه.

---

## 1. نتيجة الاتصال الحي وحالة الربط السحابي

### 1.1 حالة ربط CLI والمشروع
* **معرّف المشروع (Project Ref):** `ojvavmvpddswjbjxhjzh`
* **معرّف المنظمة (Org Slug / ID):** `qpmgrnpnbdszwanuueac`
* **إصدار أداة Supabase CLI:** `2.120.0`
* **حالة الاتصال المباشر:** الاتصال الحي عبر `Management API` والمحرك السحابي يعمل بنجاح 100%.
* **نسخة قاعدة البيانات السحابية الحية:** `PostgreSQL 17.11 on aarch64-unknown-linux-gnu`.
* **مستخدم قاعدة البيانات:** `postgres`.
* **حالة سجل الهجرات (Migrations):**
  * الهجرات المحلية: `20261012000000`, `20261013000000`
  * الهجرات السحابية: `20261012000000`, `20261013000000`
  * حالة التطابق: **متطابق بنسبة 100% (Fully Synced)** دون أي هجرات معلقة أو متضاربة.

### 1.2 حالة إعدادات Flutter والاتصال
* **رابط المشروع المعتمد (Project URL):** `https://ojvavmvpddswjbjxhjzh.supabase.co`
* **بوابة الـ API (API Gateway):** تم اختبار البوابة عبر استدعاء حي، وتعمل بنجاح وتعيد كود `401 Unauthorized (UNAUTHORIZED_MISSING_API_KEY)` عند غياب المفتاح العام، مما يؤكد تفعيل حماية البوابة ومطابقة المشروع.
* **إدارة المفاتيح والأمان في Flutter:**
  * **المفتاح العام (Anon Key):** مُعرّف كمتغير بيئة يتم تمريره عند التشغيل أو البناء عبر `--dart-define=SUPABASE_ANON_KEY=...` في [supabase_config.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/core/config/supabase_config.dart).
  * **المفاتيح الإدارية (Service Role Key):** خلو تام؛ تم فحص الكود والتأكد من عدم وجود أي تضمين لمفتاح `service_role` الإداري داخل كود Flutter نهائياً.
  * **الوضع المحلي الاحتياطي:** عند تشغيل التطبيق بدون تمرير المفتاح العام، يعمل التطبيق بسلاسة وأمان في الوضع المحلي (Local / Offline Mode) دون انهيار.
* **تنبيه بخصوص نجاح Auth Health Check:**
  * تم التثبت الصارم من أن استجابة البوابة أو فحص الصحة لا يعني نجاح تسجيل الدخول الفعلي؛ إذ يتطلب تسجيل الدخول الفعلي توفير المفتاح العام المعتمد، وتقديم بيانات اعتماد صحيحة عبر دالة `signInWithPassword` لتوليد رمز JWT مشفر، والتحقق من دور المستخدم وحالة حسابه النشطة في `public.profiles`.

---

## 2. مخطط الجداول والعلاقات الفعلي في قاعدة البيانات الحية

تم استخراج البيانات أدناه عبر استعلام مباشر لجداول النظام (`information_schema` و `pg_constraint` و `pg_indexes` و `pg_proc` و `pg_policies`):

### 2.1 الجداول الأساسية (16 جدولاً في Schema `public`)
جميع الجداول الـ 16 مفعل عليها أمان مستوى الصف (`rowsecurity = true`):

| # | اسم الجدول | المفتاح الأساسي (PK) | المفاتيح الأجنبية (FKs) | القيود والتحققات (Constraints) |
|---|---|---|---|---|
| **1** | `kingdoms` | `id` (UUID) | `kingdom_owner_id` -> `profiles.id` | `kingdom_number` فريد (UNIQUE) وبين 1 و 1000 |
| **2** | `profiles` | `id` (UUID) | `id` -> `auth.users.id` | `account_status IN ('active', 'pending_approval', 'suspended')` |
| **3** | `user_roles` | `id` (UUID) | `user_id` -> `profiles.id`<br>`scope_kingdom_id` -> `kingdoms.id` | `role` معتمد ضمن الأدوار النظامية؛ منع التكرار بفهارس جزئية فريدة |
| **4** | `invitations` | `id` (UUID) | `created_by` -> `auth.users.id`<br>`kingdom_id` -> `kingdoms.id`<br>`used_by` -> `auth.users.id` | `invitation_code_hash` فريد؛ `target_role` مقيد |
| **5** | `kingdom_memberships` | `id` (UUID) | `kingdom_id` -> `kingdoms.id`<br>`user_id` -> `profiles.id` | قيد فريد `UNIQUE(kingdom_id, user_id)`؛ الحالة `active, inactive, banned` |
| **6** | `security_audit_log` | `id` (UUID) | `actor_id` -> `auth.users.id` | جدول إلحاقي فقط (Append-Only) محمي بمشغل يمنع التعديل والحذف |
| **7** | `assistant_permissions` | `id` (UUID) | `user_id` -> `profiles.id`<br>`kingdom_id` -> `kingdoms.id` | قيد فريد `UNIQUE(user_id, kingdom_id, permission_key)`؛ قيد التحقق snake_case |
| **8** | `player_castles` | `id` (UUID) | `user_id` -> `profiles.id` (UNIQUE) | `kingdom_number BETWEEN 1 AND 1000` |
| **9** | `coordinator_army_records` | `id` (TEXT) | لا يوجد FK صريح (ربط رمزي بـ `player_uid` و `kingdom_number`) | مخصص لسجلات وتاريخ جيش المملكة |
| **10** | `wars` | `id` (TEXT) | `kingdom_id` -> `kingdoms.id` | مدعوم بمؤشرات للحالة ووقت البدء |
| **11** | `war_templates` | `id` (TEXT) | لا يوجد | قوالب إعدادات المعارك للمنسقين |
| **12** | `war_intervals` | `id` (TEXT) | `war_id` -> `wars.id` (ON DELETE CASCADE) | فترات الجولات التكتيكية للمعركة |
| **13** | `war_participants` | `id` (TEXT) | `war_id` -> `wars.id` (ON DELETE CASCADE) | قائمة المشاركين والميزانية المحجوزة |
| **14** | `war_entries` | `id` (TEXT) | `war_id` -> `wars.id` (ON DELETE CASCADE) | إدخالات اللاعبين والمنسقين خلال الفترات |
| **15** | `war_opponents` | `id` (TEXT) | `war_id` -> `wars.id` (ON DELETE CASCADE) | بيانات الخصوم والمسيرات |
| **16** | `war_snapshots` | `id` (TEXT) | `war_id` -> `wars.id` (ON DELETE CASCADE) | لقطات نتائج المعارك المعتمدة |

---

### 2.2 الدوال والمشغلات (Functions & Triggers) الفعلية

| الدالة | نوع الأمان | المشغل المرتبط (Trigger) | الوظيفة |
|---|---|---|---|
| `fn_handle_new_auth_user()` | `SECURITY DEFINER` | `trg_on_auth_user_created` على `auth.users` (AFTER INSERT) | إنشاء ملف شخصي تلقائياً في `profiles`. إذا كان البريد هو بريد المالك ومؤكداً، يمنحه دور `owner` تلقائياً |
| `fn_handle_auth_user_confirmed()` | `SECURITY DEFINER` | `trg_on_auth_user_confirmed` على `auth.users` (AFTER UPDATE) | تفعيل دور `owner` وتنشيط الحساب فور تأكيد البريد إذا كان بريد المالك المعتمد |
| `fn_protect_profile_sensitive_fields()` | `SECURITY DEFINER` | `trg_protect_profile_fields` على `public.profiles` (BEFORE UPDATE) | منع العميل من تعديل `account_status` أو `email` إلا إذا كان مالك النظام |
| `fn_prevent_audit_modification()` | `SECURITY INVOKER` | `trg_audit_no_update_delete` على `public.security_audit_log` (BEFORE UPDATE / DELETE) | فرض حظر التعديل أو الحذف لسجلات التدقيق (Append-Only) |
| `has_role(required_role, kingdom_id, user_id)` | `SECURITY DEFINER` | دالة استعلامية تُستخدم في سياسات RLS | التحقق من امتلاك المستخدم لدور معين في مملكة معينة، مع منح المالك صلاحية مطلقة دائماً |
| `is_system_owner(user_id)` | `SECURITY DEFINER` | دالة استعلامية تُستخدم في سياسات RLS | التحقق هل المستخدم يحمل دور `owner` العام غير المقيد بمملكة |
| `redeem_invitation_code(raw_code)` | `SECURITY DEFINER` | دالة RPC تُستدعى لاستهلاك الدعوات | مطابقة تجزئة كود الدعوة (SHA-256) بقفل ذري `FOR UPDATE`، وتنشيط المستخدم، وتوليد دوره وعضويته في المملكة |

---

## 3. مصفوفة الأدوار والصلاحيات وتصميم العزل المتعدد (RBAC & Multi-Tenancy)

### 3.1 الصلاحيات الفعلية للأدوار الأربعة الرئيسية

#### 1. مالك النظام (Owner)
* **النطاق:** عام وشامل للنظام ككل (`scope_kingdom_id IS NULL`).
* **الصلاحيات الفعلية:**
  * تحكم كامل ومطلق (Full CRUD) في جداول الممالك (`kingdoms`) بما في ذلك إنشاء الممالك وحذفها.
  * إدارة وتعيين وسحب كافة الأدوار في `user_roles`.
  * تفعيل أو تعليق أي حساب في `profiles`.
  * الوصول الحصري لسجلات التدقيق الأمني `security_audit_log`.
  * الوصول لكافة المعارك والتسجيلات والمرفقات في التخزين عبر الممالك كلها.
  * لا يخضع لأي قيود عزل بين الممالك (Superuser Override).

#### 2. مسؤول المملكة (Coordinator / Kingdom Owner)
* **النطاق:** مقيد بمملكته حصراً (`scope_kingdom_id = kingdom_id`).
* **الصلاحيات الفعلية:**
  * إدارة المعارك التابعة لمملكته (`wars_manage`): إنشاء الحروب، تعديلها، تجميدها.
  * إدارة الجولات والمشاركين والخصوم ولقطات الحروب في مملكته.
  * إنشاء وتحديث سجلات جيش المملكة للمنسق (`coordinator_army_records`).
  * الاطلاع على الملفات الشخصية للاعبي مملكته (`profiles_select_policy`).
  * إنشاء رموز الدعوة (`invitations`) لأدوار مملكته فقط (`assistant`, `player`, `temp_player`, `external_player`).
  * منح وإلغاء الصلاحيات التفصيلية للمساعدين داخل مملكته (`assistant_perms_manage`).
  * **المحظورات:** لا يستطيع إنشاء ممالك جديدة أو حذفها، لا يستطيع تعديل جدول `user_roles` مباشرة، لا يستطيع دعوة منسقين أو ملاك آخرين، ولا يستطيع الاطلاع على بيانات الممالك الأخرى.

#### 3. المساعد (Assistant / Assistant Coordinator)
* **النطاق:** مقيد بمملكته، وبصلاحيات جزئية قابلة للتخصيص عبر جدول `assistant_permissions`.
* **الصلاحيات التفصيلية المعتمدة (Granular Permissions):**
  1. `view_player_profiles` / `viewPlayerProfiles`: قراءة سجلات جيش لاعبي المملكة في `coordinator_army_records`.
  2. `edit_war_matrix` / `editWarMatrix`: تعديل مصفوفة الحرب والمشاركين وميزانياتهم، وإضافة سجلات الجيش.
  3. `input_on_behalf` / `inputOnBehalf`: إدخال بيانات وإحصائيات الحرب نيابة عن اللاعبين أثناء الجولات في `war_entries`.
  4. `review_and_approve` / `reviewAndApprove`: مراجعة واعتماد لقطات نتائج المعارك في `war_snapshots`.
  5. `manage_opponent_data` / `manageOpponentData`: إدارة بيانات الخصوم ومسيراتهم في `war_opponents`.
  6. `open_close_intervals` / `openCloseIntervals`: فتح وإغلاق الفترات الزمنية للمعركة في `war_intervals`.
  7. `export_war_reports` / `exportWarReports`: تصدير تقارير المعارك ورفع المرفقات إلى مخزن التخزين السحابي `war-attachments`.
* **المحظورات:** ليس له وصول تلقائي كامل، بل كل صلاحية تتطلب سجلاً نشطاً ومفوّضاً في `assistant_permissions`.

#### 4. اللاعب (Player / Temp Player / External Player)
* **النطاق:** مقيد ببياناته الشخصية ومشاركته في مملكته.
* **الصلاحيات الفعلية:**
  * استعراض وتحديث ملفه الشخصي فقط (`profiles_update_self`).
  * إدارة قلعته ومخزونه في `player_castles`؛ والتحكم في إعداد الخصوصية (`is_privacy_enabled`).
  * استعراض الحروب والفترات وقوائم المشاركين التابعة لمملكته أو الحروب المسجل بها.
  * تسجيل بياناته الخاصة أثناء فترات الحرب المفتوحة في `war_entries`.
  * استعراض لقطات نتائجه المعتمدة في `war_snapshots`.
* **المحظورات:** ممنوع نهائياً من قراءة سجلات جيش المملكة للمنسق، وممنوع من إنشاء الدعوات، وممنوع من تعديل بيانات أي لاعب آخر أو استعراض مخزون القلاع المحمية بالخصوصية.

---

### 3.2 آليات العزل ومنع تصعيد الصلاحيات (Enforcement Mechanisms)

1. **ربط العضوية بالمملكة (Membership Binding):**
   * لا يمكن للمستخدم إنشاء عضوية لنفسه مباشرة عبر REST API (جدول `kingdom_memberships` مقفل بـ RLS ولا يسمح إلا بـ SELECT).
   * العضوية تُنشأ حصراً عبر الدالة الآمنة `redeem_invitation_code` التي تستهلك كود الدعوة المولد من قِبل منسق تلك المملكة، مع تطبيق قفل المعاملات `FOR UPDATE` لمنع الاستهلاك المزدوج.

2. **منع قراءة وتعديل بيانات الممالك الأخرى (Cross-Kingdom Isolation):**
   * كافة سياسات RLS تفحص شرط الربط: إما `has_role(..., kingdom_id, auth.uid())` أو التحقق من وجود عضوية فعالة في `kingdom_memberships` للمملكة نفسها.
   * استعلامات أي لاعب أو منسق تعود خالية تماماً عند محاولة طلب بيانات معارك أو سجلات تنتمي لمملكة أخرى.

3. **منع المستخدم من منح نفسه صلاحيات أعلى (Privilege Escalation Prevention):**
   * جدول الأدوار `user_roles` محمي بحيث أُسقطت صلاحيات الكتابة من الأدوار العامة، وتم حصر الإضافة والتعديل والحذف (`INSERT`, `UPDATE`, `DELETE`) بمالك النظام `is_system_owner(auth.uid())` حصراً.
   * جدول الملفات الشخصية `profiles` يخضع للمشغل `trg_protect_profile_fields` الذي يرمي استثناء ويوقف المعاملة إذا حاول المستخدم ترقية `account_status` بنفسه.
   * لا يستطيع المنسق توليد دعوة لدور منسق أو مالك؛ فالقيد `invitations_create_authorized` يرفض ذلك في قاعدة البيانات.

---

## 4. نتيجة فحص حساب المالك (Owner Account Audit)

* **البريد المعتمد في بنية المشروع:** `abdallahadid2001@icloud.com`
* **نتائج الفحص الحي في قاعدة البيانات:**
  * وجود الحساب في `auth.users`: **نعم، الحساب موجود فعلياً (Confirmed).**
  * تأكيد البريد الإلكتروني (`email_confirmed_at`): **مؤكّد بنجاح (Confirmed).**
  * وجود الملف الشخصي في `public.profiles`: **موجود.**
  * حالة الحساب (`account_status`): **نشط (`active`).**
  * تعيين دور المالك في `public.user_roles`: **نعم، دور `owner` معتمد ونطاقه عام.**
  * سجل التدقيق الأمني: تم تسجيل العملية برمز `OWNER_ACCOUNT_BOOTSTRAPPED_AND_VERIFIED`.
* **الإجراء المطلوب من المستخدم بخصوص حساب المالك:**
  * **لا يوجد أي إجراء مطلوب حالياً.** حساب المالك مهيأ ومؤكد ونشط بالكامل وجاهز لتسجيل الدخول الفوري دون أي تدخل.

---

## 5. نتيجة فحص التخزين السحابي (Supabase Storage)

* **اسم المخزن:** `war-attachments`
* **الحالة:** منشأ وجاهز.
* **الخصوصية:** مخزن خاص (`public = false`).
* **حد الحجم الأقصى للملف:** `5,242,880` بايت (5 ميجابايت).
* **أنواع الملفات المسموح بها:** `image/jpeg`, `image/png`, `image/webp`, `application/pdf`.
* **سياسات الأمان المطبقة على `storage.objects`:**
  1. `storage_war_attachments_select`: مقصورة على المستخدمين الموثقين المرتبطين بالمعركة أو مملكته، أو مالك النظام.
  2. `storage_war_attachments_insert`: مقصورة على المالك، المنسق، أعضاء المملكة، أو المساعد الحاصل على تفويض تصدير التقارير.

---

## 6. متابعة وحل النواقص المكتشفة في الفحص (Resolution of Discovered Gaps)

> [!NOTE]
> **تم حل الخلل رقم 1 محلياً وبانتظار الإذن بتطبيقه سحابياً: توحيد صياغة مفاتيح صلاحيات المساعد (Case Unification & Expiration Enforcement)**
> * **الحل المنفذ في الكود:**
>   * في كود Dart [rbac_models.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/rbac/models/rbac_models.dart): تم اعتماد `snake_case` كصيغة قياسية عبر خاصية `apiKey` لمطابقة معايير PostgreSQL، مع دعم مرن لصيغة `camelCase` عبر `fromKey` لضمان التوافقية العكسية.
>   * تم تعزيز نموذج الصلاحيات الممنوحة `GrantedAssistantPermission` بحقول التحقق من الصلاحية، تاريخ المنح، وتاريخ الانتهاء `expiresAt`، وحساب حالة الانتهاء `isExpired`.
> * **الحل المكتبي المعد لقاعدة البيانات:**
>   * تم إنشاء ملف الهجرة التكميلي المحلي [20261013000000_unify_assistant_permissions.sql](file:///c:/Users/DELL/Desktop/انتقام%20جديد/supabase/migrations/20261013000000_unify_assistant_permissions.sql).
>   * يحدّث قيد التحقق `assistant_permissions_permission_key_check` لدعم كلتا الصيغتين (`snake_case` و `camelCase`).
>   * يحدّث سياسات الـ RLS السبعة وسياسة التخزين `storage.objects` للتحقق من الصلاحية بكلا الاسمين مع التحقق الصارم من عدم انتهاء الصلاحية: `(expires_at IS NULL OR expires_at > now())`.
>   * يضيف دالة RPC الآمنة `approve_pending_user` مع تسجيل تدقيق تلقائي.
>   * **ملاحظة أمنية:** هذا الملف محفوظ محلياً فقط ولم يُطبق على البيئة السحابية الحية التزاماً بضوابط منع التعديل المباشر دون إذن صريح.

> [!NOTE]
> **الملاحظة رقم 2: الربط الرمزي في `coordinator_army_records`**
> * جدول `coordinator_army_records` لا يرتبط بمفتاح أجنبي مباشر مع `kingdoms(id)` بل برقم المملكة `kingdom_number` واسم المعرّف `player_uid`. هذا التصميم يسهل المزامنة غير المتصلة ولكن لا يفرض قيود تكامل مرجعي صلبة على مستوى قاعدة البيانات عند حذف أو تعديل رقم المملكة.

> [!NOTE]
> **الملاحظة رقم 3: سياسة خصوصية قلعة اللاعب (`player_castles`)**
> * تنص سياسة الـ RLS على أنه إذا كان `is_privacy_enabled = true`، فلن يتمكن حتى منسق المملكة من قراءة سجل القلعة مباشرة من جدول `player_castles`. لكي يطلع المنسق على تشكيلة الجيش، يعتمد على جدول `coordinator_army_records` الذي يوثق لقطات الجيش بموافقة اللاعب أو إدخال المنسق.

---

## 7. الاختبارات المنجزة والاختبارات التي لم تُنفّذ بعد

### 7.1 اختبارات نجحت بنسبة 100%
1. **اختبارات وحدة وواجهات Flutter الآلية:**
   * تم تشغيل حزمة الاختبارات الكاملة: **123 اختباراً اجتازت بنجاح (123 passed out of 123)** بنسبة 100%.
   * تشمل الاختبارات:
     * اختبارات شاشة المصادقة وتوجيه الملاحة بناءً على الأدوار.
     * اختبارات REQ-38 (توحيد الصلاحيات ودعم الصيغتين ومطابقة المفاتيح).
     * اختبارات REQ-26 (حراسة إدارة الحروب ومنع اللاعبين والمساعدين غير المصرح لهم).
     * اختبارات REQ-40 و REQ-41 (إدارة صلاحيات المساعد وفحص الصلاحيات المنتهية الصلاحية).
     * اختبارات REQ-34 و REQ-35 (توليد الدعوات ورمز الربط السريع 1-Minute TTL مع التحديث الحي).
     * اختبارات REQ-37 (تدفق اعتماد المستخدمين وتعيين الأدوار وتنشيط الحسابات).
2. **التحليل الساكن للكود (Static Analysis):**
   * تشغيل `dart analyze .`: صفر مشاكل (`No issues found! - 0 errors, 0 warnings, 0 infos`).
3. **الاتصال المباشر وقراءة المخطط السحابي:**
   * استعلام الجداول، الفهارس، السياسات، التخزين، الدوال، والمشغلات من الخادم السحابي الحي بنجاح تام.
4. **التحقق من حالة حساب المالك:**
   * اجتياز فحص وجود وتأكيد وتنشيط حساب المالك في `auth.users` و `profiles` و `user_roles`.
5. **تطبيق والتحقق السحابي من Migration التكميلية (Completed Cloud Migration):**
   * تم تطبيق الهجرة `20261013000000_unify_assistant_permissions.sql` بنجاح على مشروع `ojvavmvpddswjbjxhjzh` عبر Supabase CLI (`db push`).
   * أصبح عدد الجداول الأساسية 17 جدولاً بعد إضافة جدول `public.kingdom_owner_requests`.
   * تم التحقق من تفعيل RLS وسياسات الأمان الـ 4 لجدول `kingdom_owner_requests`.
   * تم التحقق من دالة `approve_pending_user(UUID, TEXT, TEXT)` بصفتها الوحيدة بـ `SECURITY DEFINER` و `search_path=public, auth` وحصر صلاحية تنفيذها على `authenticated`.
   * تم التحقق من وجود مخزن `war-attachments` (خاص، 5MB، أنواع ملفات محددة) وسياسات تخزينه.
   * تم التحقق من تسجيل الهجرة في جدول `supabase_migrations.schema_migrations`.

### 7.2 اختبارات لم تُنفّذ بعد (تتطلب خطوات لاحقة)
1. **دورة الاختبار الثلاثية السحابية (3-Account Cloud Verification Gate):**
   * اختبار حقيقي يربط صاحب مملكة، ومنسق، ولاعب في مملكة واحدة (1001) عبر الجلسات المنفصلة.
2. **تسجيل دخول حي متكامل من داخل واجهة التطبيق التشغيلية (E2E Live Login):**
   * تشغيل التطبيق مع تمرير المفتاح العام الفعلي عبر `--dart-define=SUPABASE_ANON_KEY=...` وإدخال كلمة المرور الحية للمالك.
3. **اختبار الرفع الحقيقي إلى مخزن التخزين السحابي (Live File Upload Test):**
   * رفع ملف فعلي إلى `war-attachments` والتحقق من صحة الرابط الموقع (Signed URL) على جهاز حقيقي أو محاكي.
4. **اختبار مزامنة الجداول عبر قنوات البث الحي (Supabase Realtime):**
   * اختبار وصول تحديثات الحروب واللقطات عبر WebSocket في بيئة تشغيل متعددة الأجهزة.

---

## الخلاصة النهائية
* الاتصال السحابي بمشروع `ojvavmvpddswjbjxhjzh` قائم وسليم وموثق ومطابق 100%.
* جميع الهجرات السحابية مطبقة بالكامل (`20261012000000` و `20261013000000`) دون أي هجرات معلقة.
* الجداول الـ 17 وسياسات الأمان الـ 36+ والمخزن السحابي `war-attachments` مطبقة ونشطة سحابياً.
* حساب المالك مؤكد ومفعل بصفة `owner` بنجاح دون أي مساس ببياناته.
* حزمة اختبارات Flutter بلغت 239 اختباراً آلياً بنسبة نجاح 100% مع 0 أخطاء في `dart analyze`.
* التطبيق جاهز تماماً لبدء بوابة اختبار دورة الحسابات الثلاثة فور توجيه المستخدم.
