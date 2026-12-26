# ARCHITECTURE.md — المرجع المعماري المعتمد لمشروع «انتقام السلاطين»

> **الحالة:** وثيقة معمارية تأسيسية ملزمة لجميع مراحل التطوير والـ MVP  
> **الإصدار:** 3.1.0 (النسخة المدققة هندسياً — نوفمبر 2026 — تضمين أنماط أمان معتمدة من المراجعة الشاملة)  
> **البيئة المعتمدة:** Flutter Web أولاً (مع التوافق الكامل مع الهواتف والشاشات الكبيرة) + Supabase (PostgreSQL / RLS / Auth / Storage).  
> **المرجع التنفيذي التكميلي:** [docs/product/IMPLEMENTATION_PLAN.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/IMPLEMENTATION_PLAN.md)  
> **قاعدة ملزمة:** لا يجوز اتخاذ أي قرار برمجي يخالف المبادئ المعمارية الموثقة في هذا الدليل.

---

## فهرس المحتويات
1. [المبادئ المعمارية الحاكمة وحدود الويب](#1-المبادئ-المعمارية-الحاكمة-وحدود-الويب)
2. [تصنيف مستويات تخزين البيانات الثلاثة](#2-تصنيف-مستويات-تخزين-البيانات-الثلاثة)
3. [هيكل الطبقات وتوزيع المسؤوليات (Feature-First Architecture)](#3-هيكل-الطبقات-وتوزيع-المسؤوليات-feature-first-architecture)
4. [المصادقة، الصلاحيات، وعزل الممالك (Auth, RBAC & RLS)](#4-المصادقة-الصلاحيات-وعزل-الممالك-auth-rbac--rls)
5. [نموذج القلاع، تعدد الملكية، وحراسة الخصوصية](#5-نموذج-القلاع-تعدد-الملكية-وحراسة-الخصوصية)
6. [إدارة التزامن، فض التعارض، والقفل التفاؤلي (Concurrency & Optimistic Locking)](#6-إدارة-التزامن-فض-التعارض-والقفل-التفاؤلي-concurrency--optimistic-locking)
7. [توقيت الخادم الموثوق مقابل وقت جهاز العميل (Server UTC vs Client Clock)](#7-توقيت-الخادم-الموثوق-مقابل-وقت-جهاز-العميل-server-utc-vs-client-clock)
8. [سجل التدقيق الأمني الشامل (Security Audit Trail)](#8-سجل-التدقيق-الأمني-الشامل-security-audit-trail)
9. [استراتيجية الاختبارات وضمان الجودة المعتمدة](#9-استراتيجية-الاختبارات-وضمان-الجودة-المعتمدة)

---

## 1. المبادئ المعمارية الحاكمة وحدود الويب

1. **استهداف Flutter Web أولاً (Web-First with High Responsiveness):**
   * المنصة موجهة للعمل عبر المتصفح أولاً، مع تصميم أصيل ومتجاوب بالكامل مع شاشات الهواتف والشاشات الكبيرة.
   * تجنب التعقيد المفرط لآليات المزامنة الخلفية غير المتصلة (Full Offline 3-Way Merge)؛ بل نعتمد على استقرار الاتصال السحابي (Online-First) مع حفظ محلي للمسودات وإعدادات العرض.
2. **محركات الحساب نقية ومحلية 100% (Pure Client-Side Computation):**
   * كافة العمليات الحسابية التكتيكية (التدريب، العلاج وعنق الزجاجة، المسيرات، الوحوش، وتكاليف جداول التطوير) تُنفذ داخل المتصفح عبر محركات Dart نقية (`Pure Functions`) بدون استدعاءات شبكة وبزمن استجابة فوري (Zero Latency).
3. **الأمان الدفاعي العميق (Defense-in-Depth):**
   * الصلاحيات وعزل الممالك تُفرض خادمياً عبر سياسات Row-Level Security (RLS) والقيود العلائقية والمشغلات (Triggers).
   * إخفاء الأزرار أو العناصر في واجهة Flutter هو تحسين لتجربة المستخدم (UX) وليس آلية أمان معتمدة.
4. **الهوية العربية الأصلية (Native RTL):**
   * الواجهة مبنية من اليمين إلى اليسار (RTL) مع خطوط واضحة، ومساحات لمس مريحة للهواتف (Min 44x44px).
   * حفظ المفاتيح البرمجية ومصطلحات قاعدة البيانات بصيغة معيارية بالإنجليزية لتسهيل التوسع المستقبلي.
5. **إدارة الحالة الخفيفة وتجنب المكتبات الثقيلة:**
   * الاعتماد على الأدوات الأصلية في Flutter: `ChangeNotifier`، `ValueNotifier`، و `StatefulWidget` البسيط للمكونات المعزولة، وتجنب تعقيدات Bloc أو Riverpod غير المبررة.

---

## 2. تصنيف مستويات تخزين البيانات الثلاثة

لإزالة أي لبس بين ما هو محلي وما هو سحابي، تصنف جميع بيانات وعمليات المنصة في 3 مستويات واضحة:

```mermaid
graph TD
    User([المستخدم والواجهة]) --> Action{طبيعة البيانات}
    
    Action -->|مسودات وتفضيلات وحسابات فورية| L1[1. التخزين المحلي Local Storage]
    Action -->|مخزون القلعة والعتاد الشخصي| L2[2. المزامنة الاختيارية Optional Cloud Sync]
    Action -->|الحسابات، الممالك، والحروب الرسمية| L3[3. السحابة المركزية الموثوقة Authoritative Cloud]

    L1 --> LocalPrefs[SharedPreferences / IndexedDB]
    L2 --> LocalPrefs
    L2 -.->|بنقر زر المزامنة| SupabaseCastles[جدول player_castles في Supabase]
    L3 --> SupabaseAuth[auth.users]
    L3 --> SupabaseProfiles[profiles & kingdoms]
    L3 --> SupabaseWars[wars & war_intervals & war_entries]
    L3 --> SupabaseSettlements[war_settlements & audit_log]
```

### تفصيل المستويات الثلاثة:

| المستوى | التعريف | أمثلة حية في المنصة | آلية التخزين والمسؤولية |
| :--- | :--- | :--- | :--- |
| **1. التخزين المحلي (Local Storage)** | بيانات شخصية خاصة بجهاز المستخدم وتفضيلاته، لا تهم المنسق أو المملكة. | إعدادات العرض (عرض الأرقام بالملايين أو الآلاف)، مسودات الحسابات غير المعتمدة، اختيار الثيم (فاتح/داكن)، وسجلات الحسابات الشخصية (حد أقصى 50). | تُحفظ محلياً في ذاكرة المتصفح (`SharedPreferences` عبر IndexedDB) ولا تُرفع للسيرفر نهائياً. |
| **2. المزامنة الاختيارية (Optional Cloud Sync)** | بيانات شخصية تخص قلعة اللاعب ومخزونه، يختار اللاعب مزامنتها ليراها على أجهزته الأخرى أو يشاركها مع منسقه. | مخزون الموارد السبعة، أعداد الجيش، أرصدة التسريعات، وقوالب معدلات التدريب. | تُحفظ محلياً فوراً، وتُرفع إلى Supabase في حقول JSONB داخل صف قلعة اللاعب في `public.player_castles` بنقر زر المزامنة مع حراسة الخصوصية. |
| **3. السحابة المركزية الموثوقة (Authoritative Cloud)** | بيانات رسمية ومشتركة تتطلب مصدراً مركزياً موثوقاً وصلاحيات مشددة. | الحسابات (`profiles`)، الممالك (`kingdoms`)، العضويات والأدوار (`user_roles`)، معارك المملكة الرسمية (`wars`)، الفترات (`war_intervals`)، الإدخالات المعتمدة (`war_entries`)، جداول التطوير المنشورة (`evolution_tables`)، وقفل التسوية النهائي (`war_settlements`). | تُدار وتُحفظ حصرياً في Supabase PostgreSQL وتخضع لسياسات RLS ومشغلات التدقيق الأمني غير القابلة للمحو (`security_audit_log`). |

---

## 3. هيكل الطبقات وتوزيع المسؤوليات (Feature-First Architecture)

يعتمد المشروع نمط **Feature-First** بحيث تُجمع ملفات كل ميزة في مجلد مستقل يحتوي على طبقاته المنفصلة:

```
lib/
├── core/                        # الخدمات المشتركة (المصادقة، التخزين، الثيم، الأدوات)
├── [feature_name]/              # مجلد الميزة (مثل: war, calculators, evolution, profile)
│   ├── models/                  # نماذج البيانات والعقود والـ Enums
│   ├── services/                # محركات الحساب النقية والمنطق المنعزل
│   ├── repositories/            # طبقة الوصول للبيانات (تنسيق القراءة والكتابة)
│   ├── screens/                 # شاشات العرض الكاملة
│   └── widgets/                 # مكونات الواجهة الصغيرة القابلة لإعادة الاستخدام
```

### قواعد الفصل الصارم بين الطبقات:
* **Presentation Layer (Screens & Widgets):** تختص حصرياً ببناء الواجهة وتنسيق العرض وتلقي تفاعلات المستخدم. يُحظر كتابة معادلات رياضية أو استعلامات SQL أو استدعاء `SupabaseClient` داخل الـ Widget.
* **Domain / Services Layer:** دوال Dart نقية (`Pure Functions`) مسؤولة عن الحسابات وقواعد اللعبة. لا تعتمد على `BuildContext` أو أي كود خاص بالواجهات، وتُختبر بنسبة 100% عبر Unit Tests مستقلة.
* **Data Access Layer (Repositories):** نقطة الاتصال الوحيدة مع مصادر البيانات (قاعدة بيانات Supabase والتخزين المحلي)، وتُرجع نماذج Dart واضحة أو استثناءات مخصصة مع عزل سياق الحسابات عبر `StorageScopeResolver`.

---

## 4. المصادقة، الصلاحيات، وعزل الممالك (Auth, RBAC & RLS)

### 4.1 دالة `has_role` وسلوك المالك الإداري:
* دالة `public.has_role(p_required_role, p_kingdom_id, p_user_id)` تفحص الدور الممنوح للمستخدم في جدول `public.user_roles`.
* **مالك النظام الإداري (`owner`):**
  - يدير الحسابات، يعتمد إنشاء الممالك، وينشر جداول التطوير العامة، ويستعرض سجل التدقيق.
  - **العزل الإداري الصارم:** محظور عليه قراءة بيانات القلاع أو المخزون الخاص باللاعبين دون سياق إداري صريح.
* **مالك المملكة (`kingdom_owner`):**
  - يدير مملكته، يعين المنسقين، ويولد رموز الدعوة والربط، ومحصور بمملكته عبر سياسات RLS.
* **المنسق (`coordinator`):**
  - ينشئ الحروب ويضبط فتراتها، يستعرض إجماليات الجيش، يدخل بالنيابة (`input_on_behalf`)، وينفذ التسوية.
* **اللاعب (`player`):**
  - يدير قلاعه ومخزونه، يستخدم الحاسبات المحلية، ويسجل إدخالاته في الفترات المفتوحة.

### 4.2 عزل الممالك على مستوى قاعدة البيانات (Kingdom Isolation):
* سياسات RLS تفحص `has_role(role, table.kingdom_id, auth.uid())` بالاعتماد على **قيمة `kingdom_id` المخزنة في الصف ذاته** داخل قاعدة البيانات، وليس على معامل مرسل من الفرونت إند.
* **سد ثغرة العزل:** ملفات الترحيل القديمة كانت تحتوي على شرط `OR kingdom_id IS NULL` في سياسات الحروب؛ تم إعداد مسودة ترحيل محلية `20261129000000_remove_wars_null_kingdom_rls_bypass.sql` لإلغاء هذا الشرط وإلزام إسناد كل حرب لمملكة محددة حتمياً.

### 4.3 حل الدور الموثوق للعمليات الحساسة (Authoritative Role Resolution - D-114):
* **المشكلة:** كان `WarRepository.saveWar()` يقبل معامل `callerRole` من الفرونت إند، مما يسمح بانتحال الدور.
* **الحل:** إزالة معامل `callerRole` كلياً من `saveWar()` في `WarRepository` و `LocalWarRepository` و `OfflineFirstWarRepository`.
* **التنفيذ:** دالة `LocalWarRepository.resolveAuthoritativeWarRole()` (تستخدمها كل من `LocalWarRepository` و `OfflineFirstWarRepository`) تستخلص الدور حصرياً من:
  1. جلسة `SupabaseAuthService` المصادق عليها (`currentSession`).
  2. عضوية `ActiveKingdomService` للمملكة المستهدفة (`kingdomNumber`).
* **سياسة `Default Deny`:** يُرفض الوصول فوراً بـ `UnauthorizedOperationException` لـ:
  - غير مصادق (جلسة منتهية/ملغاة).
  - دور `player` (لا ينشئ حروباً).
  - دور `assistant_coordinator` (لا ينشئ حروباً).
  - دور `owner` (معزول إدارياً عن العمليات الميدانية).
  - منسق مملكة أخرى (`kingdomNumber` لا يطابق العضوية النشطة).

### 4.4 عزل كاش المزامنة السحابية (Sync Authority Guard - D-115):
* **المشكلة:** كانت `LocalWarRepository.cacheRemoteWar` عامة ويمكن استدعاؤها من مسارات إنشاء/تعديل محلية، مما يسمح بحقن بيانات سحابية مزيفة.
* **الحل:** إضافة معامل إجباري `syncAuthority` من نوع `Object` يتحقق من كونه `OfflineFirstWarRepository` إلى `cacheRemoteWar`.
* **التنفيذ:**
  - يرفض أي مستدعٍ ليس instance من `OfflineFirstWarRepository` بـ `UnauthorizedOperationException`.
  - يفرض فحص عزل المملكة: يرفض العملية إذا اختلف `war.kingdomNumber` عن المملكة المستهدفة مع `KingdomMismatchException`.
* **النتيجة:** فقط مسار المزامنة ثنائي الاتجاه الشرعي (`OfflineFirstWarRepository._executeSyncAll()` / `syncAll()`) يمرر `syncAuthority: this` لكتابة الكاش السحابي.

### 4.5 فصل مشاركة اللاعب عن مستودع المنسق (Player Sharing Isolation - D-116):
* **المشكلة:** كان `CoordinatorArmyRepository.saveNewRecord` يقبل كتابات من أي مستدعٍ، مما يسمح للاعب أو مالك النظام بكتابة سجلات جيش مباشرة.
* **الحل (الخيار أ المعتمد):**
  - إبقاء `CoordinatorArmyRepository.saveNewRecord` محظوراً محلياً على اللاعب (`player`) ومالك النظام (`owner`).
  - تنفيذ مشاركة بيانات اللاعب للمنسق **حصرياً** عبر `PlayerCoordinatorSharingService` مع:
    - التحقق المحلي من هوية المستخدم (`SupabaseAuthService.currentSession.userId`).
    - التحقق من العضوية النشطة في المملكة (`ActiveKingdomService.activeKingdomNumber` و `availableMemberships`).
    - منع الكتابة العابرة للاعبين أو الممالك (فحص `userId` و `profile.kingdomNumber` و `kingdomNumber`).
  - المستودع `CoordinatorArmyRepository` يخدم المنسق ومساعديه فقط (قراءة اللقطات المشتركة، كتابة إدخالات بالنيابة).
* **قاعدة البيانات:** ملف الترحيل `20261129000001_coordinator_army_player_self_share_rls.sql` يضيف سياسات RLS لتمكين اللاعب من INSERT في `coordinator_army_records` لمملكته فقط، معلق محلياً بانتظار موافقة المالك على التطبيق الحي.

### 4.6 مصفوفة الصلاحيات وحالة توثيقها بالأدلة:

| الكيان / الجدول | العملية | المالك (Owner) | صاحب المملكة (KO) | المنسق (Coord) | اللاعب (Player) | حالة الحماية البرمجية |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`profiles`** | Select / Update | إدارة كاملة | قراءة أعضاء مملكته | قراءة أعضاء مملكته | قراءة وتعديل ملفه فقط | 🛡️ **[مثبتة في نصوص SQL التأسيسية]** |
| **`user_roles`** | Manage / Assign | إدارة كاملة للأدوار | تعيين المنسقين بمملكته | ممنوع | ممنوع | 🛡️ **[مثبتة في نصوص SQL التأسيسية]** |
| **`kingdoms`** | Create / Update | اعتماد الممالك | تعديل إعدادات مملكته | قراءة مملكته فقط | قراءة مملكته فقط | 🛡️ **[مثبتة في نصوص SQL التأسيسية]** |
| **`player_castles`**| Manage / Select | استعراض إداري | قراءة الملخص غير الخاص | قراءة الملخص غير الخاص | قراءة وتعديل قلاعه كاملة | ⚠️ **[تتطلب تطبيق مسودة إزالة قيد فرادة المستخدم]** |
| **`wars`** | Select / Manage | إشراف عام | إدارة حروب مملكته | إدارة حروب مملكته | قراءة الحروب المصرح له بها | 🛡️ **[مثبتة + حماية `saveWar` بـ `LocalWarRepository.resolveAuthoritativeWarRole` (D-114)]** |
| **`war_entries`** | Insert / Update | إشراف عام | قراءة واعتماد بمملكته | إدخال واعتماد بالنيابة | إدخال وتعديل أرقامه بالفترة | 🛡️ **[مثبتة في نصوص SQL التأسيسية]** |
| **`war_settlements`**| Lock & Settlement | إشراف عام | قراءة السجل النهائي | قفل وتسوية الحرب | قراءة النتائج بعد الإغلاق | ⚠️ **[ملف Migration محلي غير مطبق على Supabase الحي بعد]** |
| **`evolution_tables`**| Create / Publish | إنشاء وتعديل ونشر | قراءة الجداول المنشورة | قراءة الجداول المنشورة | قراءة الجداول المنشورة | ⚠️ **[ملف Migration محلي غير مطبق على Supabase الحي بعد]** |
| **`security_audit_log`**| Append-Only | قراءة السجل كاملاً | ممنوع | ممنوع | ممنوع (تسجيل تلقائي) | 🛡️ **[مثبتة في مشغلات SQL التأسيسية]** |
| **`coordinator_army_records`** | Select / Insert | ممنوع | قراءة ملخص المملكة | قراءة وكتابة (بالنيابة، مهام) | **INSERT عبر `PlayerCoordinatorSharingService` فقط (D-116)** | 🛡️ **[RLS مجهزة في Migration محلي، تنتظر الاعتماد الحي]** |

### 4.4 منظومة إدارة الأدوار ودورة حياة طلبات واستجابات البيانات (Phase 3 Multi-Role Administration & Data Requests):

#### الأدوار الخمسة المعتمدة في النظام:
1. **المالك العام (Owner):** إدارة المنصة، اعتماد الممالك، ونشر الجداول العامة، وهو معزول برمجياً عن واجهات اللاعبين والتنسيق الميداني التكتيكي اليومي.
2. **مالك المملكة (Kingdom Owner):** شاشة قيادة خاصة بالمملكة (`KingdomOwnerDashboardScreen`) تتيح له إدارة وتعيين وإلغاء المنسقين، واستعراض أعضاء المملكة، وسجلات الجيوش المشتركة، وتتبع طلبات البيانات الميدانية مع التقيد الصارم بنطاق مملكته.
3. **المنسق (Coordinator):** العمليات الميدانية وإدارة الحروب وإنشاء طلبات البيانات المحددة عبر لوحة وشاشة الطلبات (`CoordinatorDataRequestsScreen` / `CoordinatorDataRequestsPanel`) ومتابعة الجدول المجمع للإحصائيات وسجلات الجيوش.
4. **مساعد المنسق (Assistant Coordinator):** صلاحيات مفوضة ومحددة زمنياً بانتهاء تلقائي، يُحظر عليه تجاوز الصلاحيات الممنوحة له أو تعيين منسقين آخرين أو التعديل خارج نطاق تفويضه.
5. **اللاعب (Player):** إدارة قلعته ومخزونه محلياً، تلقي طلبات المنسق المستهدفة في تبويب مخصص وإشعار علوي، مراجعة وتعديل بيانات الاستجابة قبل الإرسال، وتأكيد الإرسال التكتيكي دون اشتراط تفعيل المزامنة السحابية الشخصية.

#### الأنواع الثلاثة الثابتة لطلبات البيانات (`DataRequestType`):
1. **تشكيلات الجيش (`armyFormations`):** أعداد تشكيلات الفئات الأربع (المشاة، الفرسان، الرماة، العربات)، الرتب، ومصابي المستشفى.
2. **أرصدة التسريعات (`speedupsBalance`):** رصيد التسريعات التفصيلي بالأيام والدقائق (بناء، بحث، تدريب، علاج، عامة).
3. **الموارد والمستشفى (`resourcesAndHospital`):** مخزون الموارد الأساسية (قمح، خشب، حديد، فضة، طاقة) وسعة ومصابي المستشفى.

#### دورة حياة الطلب والاستجابة وتجميع البيانات:
* **إنشاء الطلب:** ينشئ المنسق أو صاحب المملكة الطلب (`CoordinatorDataRequest`) مع تحديد نوع البيانات المستهدفة، المهلة الزمنية (`deadline`)، ونطاق الاستهداف (كافة أعضاء المملكة، تحالف معين، أو معرفات لاعبين محددة).
* **استقبال الطلب والتنبيه:** يظهر الطلب للاعب المستهدف في `PlayerProfileScreen` ضمن إشعار تنبيه علوي وتبويب خاص ("طلبات المنسق").
* **المراجعة والتأكيد:** يفتح اللاعب حوار الاستجابة (`_showRespondToRequestDialog`) حيث تُعبأ البيانات تلقائياً من مخزونه المحلي كمسودة، ويتاح له مراجعتها وتعديلها مع فحص صارم يمنع الأرقام السالبة، ثم الضغط على تأكيد الإرسال.
* **منع التكرار والاصطدام (Idempotency):** يُحظر إنشاء استجابات مكررة لنفس اللاعب على نفس الطلب عبر القيد المركب `(request_id, player_uid)`.
* **الجدول المجمع (Aggregated Table):** يستعرض المنسق جدولاً مجمعاً لجميع الاستجابات الواردة، مدعوماً ببطاقات مؤشرات أداء (KPIs): إجمالي المستهدفين، نسبة الاستجابة، عدد المستجيبين، المعلقين، والمتأخرين بعد انقضاء المهلة.

---


## 5. نموذج القلاع، تعدد الملكية، وحراسة الخصوصية

### 5.1 النموذج العلائقي المعتمد للـ MVP:
تخزن بيانات القلاع والمخزون في جدول موحد يدعم امتلاك المستخدم الواحد لقلعة رئيسية وقلاع مزارع (`Farms`):

```sql
-- جدول قلاع اللاعبين المعتمد في Schema
CREATE TABLE IF NOT EXISTS public.player_castles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    kingdom_number INT NOT NULL CHECK (kingdom_number > 0),
    player_uid TEXT NOT NULL,
    player_name TEXT NOT NULL,
    castle_name TEXT NOT NULL DEFAULT 'القلعة الرئيسية',
    is_primary BOOLEAN NOT NULL DEFAULT FALSE,
    alliance_tag TEXT,
    combat_power NUMERIC(20, 2) DEFAULT 0,
    castle_level INT DEFAULT 1,
    prince_level INT DEFAULT 1,
    glory_level INT DEFAULT 0,
    is_privacy_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    troops JSONB DEFAULT '{}'::jsonb,
    resources JSONB DEFAULT '{}'::jsonb,
    speedups JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_castle_game_uid UNIQUE (kingdom_number, player_uid)
);
```

### 5.2 حراسة الخصوصية (Privacy Guard):
* الحقل `is_privacy_enabled` مفعل افتراضياً (`true`).
* عندما تكون الخصوصية مفعلة، تمنع سياسة RLS المنسقين وأعضاء المملكة من قراءة حقول `troops`, `resources`, `speedups`، وتسمح فقط بقراءة المعرفات الأساسية والقوة الإجمالية للتنسيق العسكري.

### 5.3 الفصل المعماري بين المزامنة الشخصية والمشاركة التكتيكية مع المنسق (Decoupled Tactical Sharing):
* **التخزين الشخصي:** يُحفظ ملف اللاعب الكامل محلياً كأصل افتراضي تحت نطاق المستخدم والمملكة (`intiqam_usr_{uid}_k{kd}_player_profile_v1`). والمزامنة السحابية الشخصية (`CloudDataSyncService`) اختيارية يحددها اللاعب بمفتاح `isCloudSyncEnabled`.
* **المشاركة التكتيكية المستقلة:**
  1. صُممت خدمة `PlayerCoordinatorSharingService` لتمكين اللاعب من مشاركة لقطة مستقلة من بياناته (الجيش، أو الموارد، أو التسريعات) استجابة لطلب عملياتي أو بتنسيق ميداني.
  2. **عدم الاشتراط:** لا يُشترط تفعيل المزامنة السحابية الشخصية (`isCloudSyncEnabled`) حتى يستطيع اللاعب إرسال استجابته التكتيكية للمنسق.
  3. **منع التسريب الصارم:** إرسال لقطة الجيش لا يرفع ولا يكشف موارده أو تسريعاته أو بيانات قلعته الخاصة غير المختارة.
  4. **نطاق وصول المنسق:** يستعلم مستودع المنسق `CoordinatorArmyRepository` السجلات المشتركة صراحة من مفتاح المملكة المشترك (`intiqam_shared_k{kd}_coordinator_army_records_v1`) وسحابياً من جدول `coordinator_army_records`، دون أي وصول مباشر أو غير مصرح به لبيانات اللاعب الشخصية المحلية.
  5. **حوارات المراجعة المسبقة:** تتضمن واجهة اللاعب حوارات مراجعة وتأكيد مرئية تستعرض البيانات المحددة بدقة قبل إرسالها مع بيان طابع آخر مشاركة ناجحة.

---

## 6. إدارة التزامن، فض التعارض، والقفل التفاؤلي (Concurrency & Optimistic Locking)

### 6.1 آلية القفل التفاؤلي عبر عمود `version`:
* تم تضمين عمود `version INT NOT NULL DEFAULT 1` في جدول `wars` وجدول `war_entries` (ملف Migration رقم `20261029000000`).
* **طريقة العمل البرمجية:**
  1. عند جلب الإدخال، يقرأ العميل رقم الإصدار الحالي (مثلاً `version = 1`).
  2. عند إرسال التحديث، يُرسل الاستعلام شرط مطابقة الإصدار مع زيادته بمقدار 1:
     ```sql
     UPDATE public.war_entries 
     SET troops = :troops, resources = :resources, version = version + 1, updated_at = now()
     WHERE id = :entry_id AND version = :client_version;
     ```
  3. إذا قام مستخدم آخر بتعديل السجل بالتزامن، سيرتفع `version` على الخادم إلى `2`؛ وتفشل جملة الـ UPDATE معيدة `0 rows affected`.
  4. يكتشف العميل فوراً حدوث تعارض، ويرفض الكتابة الصامتة فوق تعديل الزميل.
  5. **الحفاظ على المدخلات:** لا يتم مسح مدخلات المستخدم؛ تظل محفوظة في الواجهة مع إشعار: *"تم تعديل هذا السجل من مستخدم آخر أثناء عملك. تفقد البيانات الأحدث قبل إعادة المحاولة"*.

### 6.2 منع تكرار العمليات وقفل التسوية (Idempotency):
* تعتمد عمليات تسوية الحروب على جدول `public.war_settlements`؛ حيث يُنشأ سجل التسوية بقيد فريد يمنع تكرار النقر من إنشاء تسوية مزدوجة أو تكرار خصم الاستهلاك.
* المشغل `trg_guard_settled_war_mutation` يمنع أي تعديل لاحق على المعركة بمجرد تسويتها.

---

## 7. توقيت الخادم الموثوق مقابل وقت جهاز العميل (Server UTC vs Client Clock)

1. **عدم موثوقية ساعة العميل (Untrusted Client Clock):**
   * يُحظر تماماً استخدام وقت جهاز المستخدم كمرجع لاتخاذ قرارات إغلاق فترات الحروب أو التحقق من الصلاحيات.
   * يمكن للمستخدم التلاعب بساعة جهازه المحلية، ولذلك فإن ساعة العميل تُستخدم **فقط لتنسيق العرض البصري** للمستخدم في واجهة Flutter.
2. **توقيت الخادم العالمي UTC (`CURRENT_TIMESTAMP`):**
   * خادم Supabase PostgreSQL وساعة السيرفر الموحدة بتنسيق UTC هي المرجع الحصري لكافة العمليات المشتركة:
     - إغلاق فترات الحرب (`war_intervals.end_time_utc`).
     - التحقق من نوافذ السماح (`grace_window`).
     - طوابع تسجيل الإدخالات وسجلات التدقيق (`created_at`, `updated_at`).

---

## 8. سجل التدقيق الأمني الشامل (Security Audit Trail)

* جدول `public.security_audit_log` مفعل في قاعدة البيانات ومحصن بمشغلات تلقائية:
  ```sql
  CREATE TABLE IF NOT EXISTS public.security_audit_log (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      actor_id UUID REFERENCES public.profiles(id),
      actor_role TEXT,
      action TEXT NOT NULL,
      target_entity TEXT NOT NULL,
      target_id TEXT,
      details JSONB DEFAULT '{}'::jsonb,
      ip_address TEXT,
      created_at TIMESTAMPTZ NOT NULL DEFAULT now()
  );
  ```
* **العمليات الإلزامية المسجلة تلقائياً:**
  1. اعتماد الحسابات وتغيير الأدوار (`USER_ROLE_GRANTED`, `ACCOUNT_STATUS_CHANGED`).
  2. استرداد رموز الدعوة والربط (`INVITATION_REDEEMED`).
  3. نشر وتعديل جداول التطوير الرسمية (`EVOLUTION_TABLE_PUBLISHED`).
  4. تسوية وقفل الحرب النهائي (`WAR_SETTLEMENT_LOCKED`).

---

## 9. استراتيجية الاختبارات وضمان الجودة المعتمدة

تعتمد المنصة 4 مستويات فحص صارمة لمنع ادعاء الجاهزية دون إثبات:

```mermaid
graph LR
    L1[المستوى 1: Unit Tests محركات Dart النقية] --> L2[المستوى 2: Widget Tests واجهات RTL]
    L2 --> L3[المستوى 3: Repository & State Integration Tests]
    L3 --> L4[المستوى 4: Multi-Account E2E & RLS Verification]
```

1. **المستوى 1 (Pure Unit Tests):** اختبار محركات الحساب الرياضية (667 اختباراً ناجحاً حالياً بنسبة 100%).
2. **المستوى 2 (Widget Tests):** اختبار محاذاة RTL، مكونات الإدخال بالمضاعفات، وتبديل الثيم.
3. **المستوى 3 (Integration Tests):** اختبار تدفق الشاشات والـ Repositories.
4. **المستوى 4 (Multi-Account RLS Live Verification):** تشغيل سيناريوهات واقعية متعددة الحسابات للتحقق من أن سياسات RLS تحجب السجلات فعلياً بين مستخدمين مختلفين ولا تعتمد على كود التطبيق.


---

## 10. بنية الهويات والقلاع وتعدد الحسابات (Architecture of Accounts, Identities & Castles)

### 10.1 التمييز الدقيق بين المفاهيم الثلاثة
1. **حساب المستخدم (User Account / Auth Identity):**
   * يمثله البريد الإلكتروني و `auth.users.id` في Supabase.
   * وسيلة دخول مستقلة للمنصة، ترتبط بها أدوار النظام العامة وحالة الحساب.
2. **هوية اللاعب (Player Identity):**
   * تمثل كيان اللاعب في اللعبة وارتباطه بمملكة محددة (`KingdomMembership`).
   * إذا كان الحساب بدور `Player`، فهو يمثل هوية لاعب مرتبطة بقلعته ومملكته.
3. **ملف القلعة (Castle Profile):**
   * يمثل بيانات القلعة المادية والميدانية (المستوى، القوة، الموارد، التسريعات، تشكيلات الجيش، مصابو المستشفى).
   * **الرؤية المعمارية المستقبلية (خارج نطاق الـ MVP الحالي):**
     - تمكين اللاعب من تسجيل بيانات أكثر من قلعة أو ملف لاعب (مثل القلعة الأساسية، المزارع، قلاع بديلة) من نفس الواجهة.
     - إمكانية التبديل بين واجهات اللاعبين بأسماء وبيانات مستقلة.
     - إمكانية عرض واجهة لاعب آخر أو خارجي يخضع لصلاحيات دقيقة وتفويض صريح.
   * **محددات الـ MVP الحالي:**
     - إدارة ملف لاعب وقلعة واحدة حالية لكل مستخدم لكل مملكة.
     - دعم التوسع المعماري عبر تمرير اختياري لـ `castleId` في `StorageScopeResolver` (`_c${castleId}`) دون كسر المفاتيح الحالية ودون إنشاء جداول سحابية استباقية مبكرة تثقل الـ MVP.

### 10.2 مصدر الحقيقة لبيانات اللاعب (Single Source of Truth)
* **البيانات الشخصية غير المشتركة:** التخزين المحلي هو مصدر الحقيقة الافتراضي (`Local-First`).
* **البيانات المشتركة والمزامنة السحابية:** جدول `player_castles` في Supabase يصبح مرجعاً سحابياً عند تفعيل المزامنة الاختيارية بواسطة اللاعب (`isCloudSyncEnabled = true`).
* **فض التعارض:** يعتمد طابع التعديل الزمني `updated_at` (Last-Write-Wins المستند لتوقيت UTC الموثق). لا تُستبدل بيانات محلية أحدث ببيانات سحابية أقدم.
* **الحساب الجديد:** يبدأ بحالة فارغة نظيفة تماماً (`PlayerProfile.empty()`, `isInitialized = false`)، ولا يتم اختلاق أو حشو بيانات افتراضية مثل «سلطان المجد» أو المعرف 77889900.

---

## Feature Storage, Security & Performance Matrix

يوضح الجدول التالي تحليلاً شاملاً لكافة ميزات ووظائف المنصة من حيث موقع التنفيذ، التخزين، المزامنة، التخزين المؤقت، تحديد معدل الطلبات، إدارة الجلسات، الأمان، الأداء، وحالة التنفيذ الفعلية:

| Feature ID | Feature Name | User Role | Frontend Location | Backend Location | Execution | Data Storage | Sync | Cache | Rate Limiting | Session | Security | Performance | Data Sensitivity | Current Status | Missing Controls | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **FEAT-AUTH-01** | تسجيل الدخول والمصادقة (Sign In & Auth) | All Roles | `lib/auth/screens/auth_screen.dart` | `auth.users`, `public.profiles` | Both | Hybrid (Local Token + Cloud) | Mandatory | In-Memory (GoTrue client) | غير مطبق خادمياً (يعتمد على حدود Supabase العامة) | JWT Bearer, Refresh Token, Auto-refresh 15m | Passwords hashed, TLS/HTTPS, RBAC extraction | Client-side validation, Non-blocking async | حساسة (أوراق اعتماد) | Implemented & Verified | يحتاج Rate Limiting صريح لمنع Brute-force | `supabase_auth_integration_test.dart`, `session_lifecycle_service.dart` |
| **FEAT-AUTH-02** | إنشاء الحساب واعتماده (Registration & Approval) | All Roles | `lib/auth/screens/auth_screen.dart` | `auth.users`, `public.profiles`, `public.user_roles` | Both | Cloud (Supabase DB) | Mandatory | لا يوجد | غير مطبق خادمياً في الـ MVP | Session creation upon confirmation | Account status (`pending_approval`, `active`), Trigger protection | Direct single insert | شخصية وحساسة | Implemented & Verified | تفعيل حماية تكرار الطلبات (CAPTCHA/Rate Limit) مستقبلاً | `supabase_config_and_owner_approval_flow_test.dart` |
| **FEAT-AUTH-03** | استعادة كلمة المرور (Password Recovery) | All Roles | `lib/auth/screens/auth_screen.dart` | `auth.users` via Supabase GoTrue | Both | Cloud | Mandatory | لا يوجد | غير مطبق في طبقة التطبيق | OTP / Magic Link token (24h TTL) | No plain passwords exposed (D-42) | Single API call | حساسة جداً | Implemented & Verified | منع تكرار طلبات الاستعادة المتتالية | `DECISIONS_LOG.md` (D-42) |
| **FEAT-OWN-01** | لوحة تحكم المالك العام (Owner Dashboard & Isolation) | Owner | `lib/owner/screens/owner_dashboard_screen.dart` | `public.kingdoms`, `public.profiles`, `public.user_roles` | Both | Cloud (Supabase DB) | Mandatory | In-Memory UI State | غير مطبق | Server-verified Owner role strictly | Owner Isolation (D-05), RLS policies, DB triggers | Pagination for users, lazy tab loading | حساسة (إدارة المنصة) | Implemented & Verified | إضافة Rate limiting على ترقية الأدوار | `owner_dashboard_test.dart`, `security_audit_trail_test.dart` |
| **FEAT-KNG-01** | إدارة الممالك وتعيين المنسقين (Kingdom Management) | Owner, Kingdom Owner | `lib/owner/screens/owner_kingdom_management_screen.dart` | `public.kingdoms`, `public.kingdom_memberships` | Both | Cloud (Supabase DB) | Mandatory | In-Memory list | غير مطبق | Role verification on DB | UUID keys, kingdom ownership constraint | Batch fetch with indexes | حساسة (إدارة المملكة) | Implemented & Verified | مراجعة حدود إنشاء الممالك المتكررة | `multi_kingdom_architecture_test.dart` |
| **FEAT-CRD-01** | لوحة المنسق وإدارة الجيوش (Coordinator Army Panel) | Coordinator, Assistant | `lib/coordinator/screens/coordinator_army_screen.dart` | `public.coordinator_army_records` | Both | Hybrid (Local Cache + Cloud) | Mandatory | Local scoped SharedPreferences cache | غير مطبق | Active Kingdom validation | **Coordinator isolation, Assistant permission flags، حصر كتابة اللاعب في `PlayerCoordinatorSharingService` فقط (D-116)** | Local search debounce, Multiplier inputs | تكتيكية حساسة | Implemented & Verified | تطبيق RLS صارمة عند اكتمال الربط الميداني | `coordinator_army_test.dart`, `coordinator_admin_and_permissions_test.dart` |
| **FEAT-AST-01** | تفويض صلاحيات المساعد (Assistant Permissions) | Coordinator | `lib/coordinator/screens/coordinator_admin_panel.dart` | `public.assistant_permissions` | Both | Cloud (Supabase DB) | Mandatory | In-Memory bitmask / map | غير مطبق | Active kingdom & coordinator authorization | Granular 7 permissions matrix, Server-checked | Direct RPC / row update | حساسة (صلاحيات) | Implemented & Verified | ربط انتهاء مدة التفويض بمؤقت خادمي | `coordinator_admin_and_permissions_test.dart` |
| **FEAT-PLR-01** | ملف اللاعب وإعداد القلعة الأولي (Player Profile & Onboarding) | Player | `lib/profile/screens/player_profile_screen.dart` | `public.player_castles` | Both | Hybrid (Local-First + Optional Cloud) | Optional (Player choice) | Local Storage (SharedPreferences scoped) | غير مطبق | Scoped user & kingdom session | StorageScopeResolver isolation, zero dummy data | Tabbed cards, lazy field saving | شخصية للاعب | Implemented & Verified | زر تفعيل/إلغاء المزامنة السحابية الصريح | `phase1_source_of_truth_and_sync_test.dart`, `player_profile_test.dart` |
| **FEAT-INV-01** | مخزون الموارد والتسريعات (Player Inventory) | Player | `lib/profile/screens/player_profile_screen.dart` | `public.player_castles` (JSONB) | Both | Local (Default) / Cloud (Synced) | Optional | Local scoped key | غير مطبق | User session scoped | Local encryption ready, account partitioned | Batch update, debounced save | شخصية | Implemented & Verified | تفعيل تشفير التخزين المحلي الآمن مستقبلاً | `user_partitioned_storage_and_account_switch_test.dart` |
| **FEAT-CALC-01** | حاسبة التدريب التكتيكية (Training Calculator) | All Roles | `lib/calculators/training/training_calculator_screen.dart` | لا يوجد (محرك Dart نقي) | Frontend | Local Storage (Records only) | Not Needed | Local calculation history | Not Applicable (Local) | Not required (offline capable) | Pure functions, zero client tampering risk | Zero latency, Instant math | عادية (حسابات) | Implemented & Verified | لا ينقصها شيء | `training_calculator_engine_test.dart` |
| **FEAT-CALC-02** | حاسبة العلاج وعنق الزجاجة (Healing & Bottleneck) | All Roles | `lib/calculators/healing/healing_calculator_screen.dart` | لا يوجد (محرك Dart نقي) | Frontend | Local Storage (Drafts/Records) | Not Needed | Local memory | Not Applicable (Local) | Offline capable | Pure calculation engine | Instant evaluation | عادية (تكتيكية) | Implemented & Verified | ربط قراءة المخزون من القلعة بنقرة واحدة | `healing_calculator_screen_test.dart` |
| **FEAT-CALC-03** | محول التسريعات والتوزيع الجشع (Speedup Converter) | All Roles | `lib/calculators/speedup/speedup_converter_screen.dart` | لا يوجد (محرك Dart نقي) | Frontend | Local Storage | Not Needed | Local memory | Not Applicable (Local) | Offline capable | Greedy distribution algorithm | Zero network call | عادية | Implemented & Verified | لا ينقصها شيء | `speedup_converter_engine_test.dart` |
| **FEAT-WAR-01** | إدارة الحروب التكتيكية (War Lifecycle & Setup) | Kingdom Owner, Coordinator, Player | `lib/war/screens/war_management_screen.dart`<br>`lib/war/widgets/coordinator_review_queue_panel.dart` | `public.wars`, `public.war_intervals`, `public.war_participants`, `public.coordinator_audit_logs` | Both | Hybrid (Online-First + Local Drafts) | Mandatory | Local draft cache with sync badges | غير مطبق | Server UTC clock enforcement (D-20) | **Optimistic locking (`version`), 3-way merge conflict log، `LocalWarRepository.resolveAuthoritativeWarRole` (D-114)، `syncAuthority` guard (D-115)، عزل القراءة عبر الممالك والرفض وطلب التصحيح والغلق اليدوي للفترات والأرشفة (D-118)** | Batched queries, filtered review workspace | تكتيكية حساسة للمملكة | Implemented & Verified Locally (SQL Pending Live) | تطبيق الترحيلات المحلية على Supabase الحي | `war_full_lifecycle_workspace_e2e_test.dart`, `phase4_multirole_end_to_end_integration_test.dart` |
| **FEAT-WAR-02** | واجهة إدخال اللاعب في الحرب (Player War Submission) | Player | `lib/war/widgets/player_war_view.dart` | `public.war_entries` | Both | Hybrid (Online-First + Offline Queue) | Mandatory | Local pending queue with idempotency | حماية الإرسال المزدوج محلياً | Verified interval status, review status & grace window | قفل التعديل بعد الاعتماد + عرض سبب الرفض/طلب التصحيح + `idempotencyKey` | Field visibility filtering | تكتيكية مشتركة | Implemented & Verified | تطبيق الترحيل السحابي الحي `20261130000000` | `war_full_lifecycle_workspace_e2e_test.dart`, `war_simplified_experience_and_alerts_test.dart` |
| **FEAT-WAR-03** | تسوية استهلاك الحرب وقفل التكرار (War Settlement) | Kingdom Owner, Coordinator | `lib/war/screens/war_management_screen.dart` | `public.war_settlements`, `security_audit_log` | Backend Pending Live | Cloud (Supabase DB) + Local Atomic Guard | Mandatory | لا يوجد | يمنعه القفل الذري Idempotent | Coordinator role check, Server transaction | DB unique constraint on `settlement_id`, archive seal (`isOneWayArchiveSeal`) | Single transaction execution | حساسة جداً (استهلاك) | Implemented Locally (SQL Pending Live) | تطبيق الترحيل `20261124000000` و`20261130000000` | `DECISIONS_LOG.md` (Q-36, D-118), `war_consumption_settlement_test.dart` |
| **FEAT-NOTIF-01** | تنبيهات الخصم والمسيرات (Tactical Opponent Alerts) | Coordinator | `lib/war/widgets/opponents_tab.dart` | `public.war_opponents` | Both | Local state / Cloud record | Mandatory | In-Memory alert conditions | Not Applicable (Client evaluated) | Kingdom session scoped | Opponent isolation | Reactive state evaluation | تكتيكية | Implemented & Verified | ربط تنبيهات دفع خلفية عبر Service Worker مستقبلاً | `war_simplified_experience_and_alerts_test.dart` |
| **FEAT-SRCH-01** | البحث المتقدم والتطبيع العربي (Universal Search) | All Roles | `lib/core/utils/input_utils.dart` | لا يوجد (محلي) | Frontend | Memory / Local | Not Needed | Search results memory cache | Not Applicable | None | Query normalization (همزات، تاء، أرقام) | 250ms Debounce, O(N) indexing | عامة | Implemented & Verified | لا ينقصها شيء | `input_utils_test.dart` |
| **FEAT-LIB-01** | مكتبة الجداول وتيتان 300 والإصدارات الثابتة (Evolution Tables & Versions) | Owner (Manage), All Roles (Read Published) | `lib/owner/screens/owner_evolution_management_screen.dart`<br>`lib/owner/screens/evolution_table_editor_screen.dart`<br>`lib/calculators/screens/evolution_calculator_screen.dart` | `public.evolution_categories`, `public.evolution_tables`, `public.evolution_table_versions` | Both | Hybrid (`OfflineFirstEvolutionTableRepository` + Cloud Cache) | Mandatory when Cloud Ready | Local SharedPreferences scoped cache | غير مطبق | Owner session Default-Deny guard (بدون `callerRole`) | عزل المسودات عن الإصدارات المنشورة الثابتة (`EvolutionTableVersion`)، حالة الأرشفة `archived` (D-119) | Virtualized row rendering & responsive mobile layout | عامة / تكتيكية | Implemented Locally (SQL Pending Live) | تطبيق الترحيلات `20261126000000` و`20261130000001` على Supabase الحي | `evolution_tables_versioning_and_sync_e2e_test.dart`, `titan_300_evolution_and_discount_test.dart` |
| **FEAT-SET-01** | إعدادات الجلسة والنسخ الاحتياطي (Settings & Backup) | All Roles | `lib/settings/screens/settings_screen.dart` | لا يوجد (محلي) | Frontend | Secure Local Storage / JSON export | Optional (Manual Export) | SharedPreferences | Not Applicable | Session reset on logout | AES encrypted backup option | Direct file download / upload | شخصية | Implemented & Verified | لا ينقصها شيء | `local_backup_service_test.dart` |
| **FEAT-AUC-01** | مزادات الميزات التكتيكية (Auctions) | All Roles | `lib/auctions/` (معزولة) | لا يوجد حالياً | Deferred | No Persistent Storage | Deferred | None | Deferred | Deferred | Deferred | Deferred | حساسة وتجارية | Not Implemented (Deferred D-107) | تأجيل كامل لما بعد MVP | `MVP_IMPLEMENTATION_PLAN.md` |
| **FEAT-MKT-01** | السوق والتجارة (Marketplace) | All Roles | `lib/marketplace/` (معزولة) | لا يوجد حالياً | Deferred | No Persistent Storage | Deferred | None | Deferred | Deferred | Deferred | Deferred | تجارية | Not Implemented (Deferred D-107) | تأجيل كامل لما بعد MVP | `MVP_IMPLEMENTATION_PLAN.md` |
| **FEAT-VIP-01** | العضوية المميزة وبوابات الدفع (VIP & Billing) | All Roles | `lib/vip/` (معزولة) | لا يوجد حالياً | Deferred | No Persistent Storage | Deferred | None | Deferred | Deferred | Deferred | Deferred | مالية وحساسة | Not Implemented (Deferred D-107) | تأجيل كامل لما بعد MVP | `MVP_IMPLEMENTATION_PLAN.md` |
| **FEAT-OCR-01** | استخراج البيانات الذكي من الصور (OCR & Cloud Media) | Owner | `lib/knowledge/services/ocr_service.dart` | Supabase Storage `knowledge-images` (معد محلياً) | Deferred Cloud | Local Mock / Web Native | Deferred | Local draft memory | Deferred | Deferred | Cloud upload deferred (D-108) | Image compression on client | عامة | Partially Implemented (Local only) | قصرها على الحفظ المحلي في MVP وعزل السحابة | `DECISIONS_LOG.md` (D-108) |

---

## 11. المراجعة الفنية الشاملة والتوصيات العشر (Technical Analysis & 10 Deliverables)

### 1. أهم البيانات التي يجب أن تبقى سحابية إلزامياً (Top Cloud-Mandatory Data)
1. **بيانات المصادقة والأدوار:** `auth.users`, `public.profiles`, `public.user_roles` لضمان عدم تزييف الصلاحيات.
2. **عضويات الممالك وحالة الحساب:** `public.kingdom_memberships` لضمان صحة التوزيع الإداري والتحقق الخادمي.
3. **تفويضات مساعد المنسق ومددها:** `public.assistant_permissions` لمنع التلاعب الميداني بالصلاحيات.
4. **سجلات الحروب الرسمية وفترات الإدخال:** `public.wars`, `public.war_intervals`, `public.war_entries` المعتمدة.
5. **تسويات الاستهلاك المشتركة:** `public.war_settlements` لضمان منع التكرار (Idempotency) وحفظ حقوق اللاعبين والمملكة.
6. **سجل التدقيق الأمني غير القابل للمحو:** `public.security_audit_log` لمراقبة وترصد العمليات الإدارية الحساسة.
7. **الجداول المرجعية الرسمية المعتمدة:** التي ينشرها المالك أو المنسق لتكون مرجعاً موحداً لكافة الحسابات.

### 2. البيانات التي يمكن إبقاؤها محلية افتراضياً (Local-by-Default Personal Data)
1. **سجلات الحاسبات الشخصية:** نتائج حاسبة التدريب، العلاج، ومحول التسريعات.
2. **المسودات المؤقتة:** القيم غير المكتملة أو غير المحفوظة في الشاشات.
3. **تفضيلات الواجهة والعرض:** مثل تفعيل الثيم الداكن، خيارات تنسيق الأرقام، وتكبير الخط.
4. **مخزون القلعة الشخصي غير المشارك:** الموارد والتسريعات الخاصة باللاعب ما لم يختر تفعيل المزامنة السحابية.
5. **الملاحظات التكتيكية وقوالب العتاد الشخصية (Loadouts):** التي يستخدمها اللاعب لتنظيم عتاده الداخلي.

### 3. البيانات التي تحتاج مشاركة اختيارية أو مشروطة (Conditional / Shared Data)
1. **قوة القلعة وأعداد الجيش ومصابو المستشفى:** محلية افتراضياً، وتصبح مشتركة مع المنسق عند موافقة اللاعب ومشاركته في الحرب أو بطلب إدخال رسمي.
2. **بيانات مخزون القلعة للمزامنة السحابية:** مشروطة بتفعيل خيار `isCloudSyncEnabled` في إعدادات اللاعب.
3. **حالة درع السلام (Peace Shield):** محلية افتراضياً وتشارك تكتيكياً مع المنسق للمراقبة وحماية المملكة عند تمكين مشاركة القلعة.
4. **سجلات إدخال الحرب:** لا تصبح جزءاً من الإحصائيات الرسمية للمملكة إلا بعد اعتماد المنسق (`is_approved = true`).

### 4. الميزات التي تفتقر إلى تحديد معدل الطلبات (Features Lacking Rate Limiting)
1. **شاشات تسجيل الدخول واستعادة الحساب:** لا يوجد حد للطلبات البرمجية المباشرة (خطر Brute-force).
2. **عمليات تغيير الأدوار واعتماد الحسابات في لوحة المالك:** تفتقر للتحديد الزمني لتكرار العمليات.
3. **إرسال استجابات إدخالات الحرب من واجهة اللاعب:** يمكن نظرياً إرسال إدخالات متكررة بسرعة عالية.
4. **استعلامات البحث والقراءة من Supabase:** تفتقر للـ Throttling الميداني عند تكرار طلب القراءة.
* *التوصية:* تطبيق Rate Limiting على مستوى Nginx / Supabase Kong وEdge Functions في مرحلة التوسيع الأمني P1 دون مساس بـ MVP الآن.

### 5. الميزات التي تحتاج تحسين إدارة الجلسات (Features Needing Session Management Improvements)
1. **التعامل مع انتهاء صلاحية الـ Token أثناء التواجد في الشاشات:** تحسين إشعار المستخدم اللطيف وإعادة التجديد التلقائي الشفاف دون تجميد الواجهة.
2. **التحقق الصارم من حالة الحساب عند كل عملية حساسة:** التحقق ليس فقط في AuthGate بل كفحص متكرر قبل تنفيذ أي استعلام خادمي.
3. **إلغاء وتطهير الجلسة تماماً على الأجهزة المشتركة:** التأكد من مسح كافة الكائنات في الذاكرة الحية عند النقر على تسجيل الخروج.

### 6. الميزات التي تحتاج إلى تخزين مؤقت أو تحسينه (Features Needing Cache Improvements)
1. **الجداول المرجعية وتيتان 300:** تحتاج كاش محلي بمدة صلاحية واضحة (TTL) مع إبطال يعتمد على رقم إصدار الجدول (`version`).
2. **عضويات الممالك والصلاحيات:** تحتاج تخزيناً مؤقتاً في الذاكرة (`In-Memory TTL Cache`) لتفادي إعادة الجلب المتكرر عند التنقل بين الشاشات.
3. **سجلات جيش المنسق:** تحتاج تحسين استراتيجية الإبطال التفاؤلي عند إجراء تعديل جزئي.

### 7. أكبر مصادر الضغط غير الضروري على الخادم (Biggest Sources of Server Pressure)
1. **إعادة جلب العضويات والصلاحيات في كل شاشة:** استدعاءات متكررة لـ `loadMemberships()` و `getEffectiveRole()`.
2. **محاولات المزامنة السحابية غير المفلترة:** محاولة رفع بيانات غير معدلة أو حسابات فارغة (تم حلها الآن بمنع رفع `!isInitialized`).
3. **استرجاع كافة سجلات الحروب السابقة دفعة واحدة:** غياب الترقيم (Pagination) لبيانات المشاركين والإدخالات في الحروب الكبيرة.

### 8. أولويات معالجة الفجوات (Priorities Matrix: P0, P1, P2)
* **P0 (فوري ولازم للـ MVP الحالي - تم تنفيذه):**
  - منع اختلاق بيانات وهمية (سلطان المجد / 77889900) للحساب الجديد.
  - توحيد مصدر الحقيقة وعزل التخزين المحلي بالمستخدم والمملكة والقلعة.
  - جعل المزامنة السحابية اختيارية بقرار اللاعب (`Local-First`).
  - عزل الأدوار غير المعتمدة للـ MVP في شاشة انتظار صريحة.
* **P1 (المرحلة القادمة - استقرار المنصة وإدارة الحروب):**
  - تطبيق الترقيم (Pagination) لسجلات إدخالات الحروب والجيوش.
  - كاش ذكي بـ TTL للجداول المرجعية والعضويات.
  - تطبيق Throttling لعمليات الإدخال الميدانية المتزامنة.
* **P2 (مستقبلي لما بعد الـ MVP):**
  - Rate Limiting صارم على نقاط نهاية Supabase والبروكسي.
  - بنية تعدد القلاع والتبديل بين الواجهات ومشاركة P2P.
  - تنبيهات الدفع المباشرة WebPush / FCM.

### 9. توصيات لا تحتاج تغييرات معمارية كبيرة (Low-Hanging Fruit Recommendations)
1. ضبط مدة Debounce على حقول الإدخال النصي ومحددات التمرير بـ 300ms.
2. تفعيل ضغط الـ Payload للطلبات المحلية قبل الحفظ في SharedPreferences.
3. اعتماد `const` و `ValueListenableBuilder` لتقليل إعادة بناء الواجهات.
4. إغلاق المؤقتات المفتوحة (Timers) فور مغادرة الشاشة لمنع استهلاك الذاكرة.

### 10. توصيات مستقبلية مؤجلة (Deferred Future Recommendations)
1. تفعيل نظام قاعدة البيانات المحلية المدمجة المتقدمة (Drift/SQLite) عند تجاوز السجلات المحلية 5000 سجل.
2. دعم المزامنة بتقنية CRDTs أو 3-Way Merge المتقدم على مستوى الحقول للتعديلات المشتركة في وضع عدم الاتصال الطويل.
3. تنفيذ بنية كاملة لإدارة المزارع والقلاع المتعددة بحساب واحد مع واجهات مستقلة.

---

### 11. التحديث المعماري للتشغيل الحالي (نوفمبر 2026 — الأدوار الأربعة وحرب الممالك)
* **الأدوار التشغيلية المعتمدة:** `owner`، `kingdom_owner`، `coordinator`، `player` (مع عزل `assistantCoordinator` والأدوار المؤقتة/الخارجية في شاشة تأجيل صريحة داخل `AuthGate`).
* **الحوكمة المركزية للميزات (`FeatureRegistryService`):** فصل إتاحة وإخفاء الميزات حسب الدور/المملكة/اللاعب (`feature_definitions` و`kingdom_feature_entitlements`) عن صلاحيات قراءة بيانات اللاعبين الخاصة.
* **الحصص والعضوية الأحادية:** تفرض الهجرة المحلية `20261130000002` والمنطق المحلي حصص الممالك والعضوية النشطة الواحدة لغير `owner`، مع دالة التسجيل المعوضة `register-with-invitation`.
* **دورة حياة `War of Kingdoms`:** تدعم `WarEntity` مراحل `draft -> setup -> preview -> approved -> published -> entry -> review -> close_intervals -> finish -> settlement -> archived` مع حقول `entryFieldDefinitions` و`customFieldValues`، ولا تظهر الحروب للاعبين قبل مرحلة `published`. (كافة الهجرات من `20261130000002` حتى `20261130000004` محلية وتنتظر التطبيق على Supabase الحي).
