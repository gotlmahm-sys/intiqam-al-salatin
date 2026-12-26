# SYSTEM_FLOWS_AND_ARCHITECTURE.md — التدفقات والمعمارية المنطقية

> **المشروع:** انتقام السلاطين — انتقام جديد (`intiqam_flutter`)  
> **آخر تحديث:** 2026-12-25  
> **قاعدة الفصل:** تفصل هذه الوثيقة بين **مخططات المنتج المستهدف** و**مخططات التنفيذ الحالي** حتى لا يُفهم الوضع الراهن على أنه مطابق للمنتج المستهدف.

---

## الجزء الأول: المعمارية وتدفقات المنتج المستهدف (`Target Product Architecture`)

### 1. مخطط سياق النظام والأدوار وعزل الممالك (المستهدف)
```mermaid
flowchart TD
    Owner["Owner (مالك النظام)"] -->|"تراخيص + حصص + جداول تطوير + تدقيق عام"| Platform["المنصة (Flutter Web + Supabase)"]
    KO["Kingdom Owner (قائد المملكة)"] -->|"دعوات أعضاء + تعيين المنسقين + إعدادات المملكة"| Kingdom["نطاق المملكة (kingdom_id)"]
    Coord["Coordinator (المنسق)"] -->|"حروب + مجموعات + جداول + طلبات بيانات"| Kingdom
    Asst["Assistant Coordinator / Kingdom Assistant (الدور الخامس - MVP)"] -->|"مهام ومجموعات وميزات مفوضة فقط"| Kingdom
    Player["Player (اللاعب)"] -->|"القلعة + الجيش + الموارد + الحاسبات + الحروب"| Kingdom
    Player -->|"موافقة صريحة (Consent & Sharing) أو منع صريح"| Coord
    Player -.->|"مقيد بالتفويض فقط"| Asst
    Owner -.->|"معزول تماماً عن مخزون القلاع والحروب"| Player
    Ext["Reinforcement / External Player (Post-MVP)"] -.->|"نطاق حرب واحدة مؤقتة فقط"| Kingdom
```

### 2. تدفق المصادقة والدعوات والاعتماد (المستهدف)
```mermaid
sequenceDiagram
    autonumber
    actor User as مستخدم جديد
    participant UI as واجهة التسجيل
    participant Auth as Supabase Auth
    participant DB as قاعدة البيانات (RLS + RPC)
    actor Admin as Owner / Kingdom Owner

    User->>UI: إدخال البريد وكلمة المرور (حظر البريد الوهمي)
    alt لديه رمز دعوة مشفر (SHA-256)
        User->>UI: إدخال رمز الدعوة
        UI->>DB: register-with-invitation (فحص الحصص ذرياً + تفعيل)
        DB-->>UI: تفعيل فوري بالدور والمملكة المحددة
    else تسجيل عادي بدون رمز
        UI->>Auth: signUp
        Auth->>DB: إنشاء ملف بحالة pending_approval
        DB-->>UI: شاشة انتظار الموافقة (مع إتاحة الحاسبات المحلية)
        Admin->>DB: اعتماد الحساب وتعيين الدور والمملكة + سجل التدقيق
        DB-->>UI: تمكين الدخول الكامل
    end
```

### 3. تدفق البيانات والـ `Consent & Sharing` وفصل النيزك والتدريع (المستهدف)
```mermaid
flowchart LR
    Local["تخزين اللاعب المحلي (StorageScopeResolver: userId + kingdomNumber)"] -->|"سحب أرصدة (قراءة فقط)"| Calc["الحاسبات النقية (Dart Engines)"]
    Local -->|"مزامنة اختيارية"| CloudCastles["player_castles"]
    Armor["نظام النيزك والتدريع (PendingArmorService)"] -->|"خصم نيزك وتسريعات فقط"| Pending["pending_armor_conversions"]
    Pending -->|"اعتماد صريح"| Army["نقل Super12 -> Armored"]
    Local -->|"بوابة Consent & Sharing (Explicit Deny يتغلب على الكل)"| CoordView["لوحة وجداول المنسق/المساعد"]
    Local -->|"لقطة مستقلة لاستجابة طلب"| Req["طلبات البيانات الثلاثة"]
    Local -->|"إدخال حرب (Server UTC + version)"| War["نظام الحرب"]
```

### 4. دورة حياة الحرب الكاملة والعلاقات (المستهدف)
```mermaid
flowchart LR
    D["draft (مسودة)"] --> S["setup (إعداد والأطراف والقالب)"]
    S --> P["preview (معاينة)"]
    P --> A["approved (معتمدة)"]
    A --> Pub["published (منشورة للاعبين)"]
    Pub --> E["entry (إدخال الفترات GMT 24h / UTC)"]
    E --> R["review (مراجعة واعتماد / إدخال بالنيابة)"]
    R --> C["close_intervals (إغلاق الفترات)"]
    C --> F["finish (إنهاء + إحصائيات دقيقة/تقديرية)"]
    F --> St["settlement (تسوية أحادية - قرار Q-36 مفتوح)"]
    St --> Arch["archived (أرشيف للقراءة فقط في RLS)"]
```

### 5. الاعتماديات بين الأنظمة
- **الهوية وعزل الممالك (`kingdom_id`)** هي الأساس لكل الأنظمة السحابية؛ لا يعمل أي جدول أو حرب بدون سياق مملكة صالح.
- **سجل الميزات الموحد (`UnifiedFeatureService`)** يربط بيانات اللاعب بـ **الجداول الديناميكية** و**الموافقات (`Consent`)** و**المقارنات** و**الإحصائيات** دون تكرار منطق الصلاحيات.
- **الحاسبات** تعتمد محلياً على بيانات القلعة (اختيارياً) وعلى **جداول التطوير المنشورة (`vN`)** الخاصة بـ `Owner`.

---

## الجزء الثاني: مخططات التنفيذ الحالي (`Current Implementation Architecture`)

> **توضيح:** يوضح هذا القسم الوضع الراهن في الكود لتبيان الفجوات والتعارضات مع المنتج المستهدف.

### 1. تدفق التوجيه الحالي في `AuthGate` (يظهر تعارض `CF-01`)
```mermaid
flowchart TD
    Start["AuthGate"] --> Check["فحص الجلسة + BootstrapContextService"]
    Check -->|"pending_approval"| Pending["شاشة انتظار الموافقة"]
    Check -->|"owner"| OwnerUI["OwnerDashboardScreen"]
    Check -->|"kingdom_owner"| KOUI["KingdomOwnerDashboardScreen"]
    Check -->|"coordinator"| CoordUI["CoordinatorWorkspaceScreen (TabBarView بسحب جانبي CF-05)"]
    Check -->|"player"| PlayerUI["MainNavigationShell (5 تبويبات)"]
    Check -->|"assistantCoordinator / assistantKingdom (CF-01)"| Deferred["_buildDeferredRoleScreen (معزول حالياً حسب D-120)"]
    Check -->|"temporary / external"| Deferred
```

### 2. مسارات مشاركة بيانات الجيش الحالية (مساران متوازيان)
```mermaid
flowchart LR
    Player["Player"] -->|"المسار الموحد الجديد"| UFS["UnifiedFeatureService + data_share_grants"]
    Player -->|"المسار القديم (لا يزال قائماً)"| PCS["PlayerCoordinatorSharingService"]
    UFS --> CoordOverview["CoordinatorFeatureOverviewPanel"]
    PCS --> CoordArmy["coordinator_army_screen.dart"]
```

---

## الجزء الثالث: ملخص الفصل بين المستهدف والحالي

| الجانب | المعمارية المستهدفة | التنفيذ الحالي |
| :--- | :--- | :--- |
| **الدور الخامس (`Assistant`)** | مفعّل في MVP ومقيّد بالمجموعات والميزات المفوضة فقط. | معزول في `AuthGate._buildDeferredRoleScreen` (`CF-01`). |
| **تجربة المنسق** | تصميم جداول كثيفة للكمبيوتر vs بطاقات مضغوطة للموبايل، ومنع السحب الجانبي. | `TabBarView` بسحب جانبي (`CF-05`) ونقص التمايز الكامل للجداول على الموبايل. |
| **مشاركة البيانات** | مسار موحد عبر `Consent & Sharing` (`UnifiedFeatureService`). | وجود `PlayerCoordinatorSharingService` بالتوازي مؤقتاً. |
| **الهوية البصرية** | `#1746A2`, `#F5F6F9`, `IBM Plex Sans Arabic`, `tabularFigures`. | `#2563EB`, `#F6F8FB` والخط معلق في `pubspec.yaml` (`OD-03`). |
