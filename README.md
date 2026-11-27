# منصة «انتقام السلاطين» التكتيكية المساعدة (Flutter)
## Revenge of Sultans Tactical Companion & War Management Platform

منصة ذكية متقدمة للتحليل التكتيكي وإدارة الحروب وتنسيق الممالك وحسابات الموارد وتطوير القلاع للعبة «انتقام السلاطين».  
مبنية بتقنية **Flutter Web** أولاً (مع التوافق الكامل مع الهواتف الذكية والشاشات الكبيرة) ومدعومة بخادم **Supabase** (PostgreSQL / RLS / Auth / Storage).

---

## 📚 دستور التوثيق المرجعي المعتمد (Lean 5+1 Architecture)

لتجنب تشتت التوثيق والبيروقراطية وتسهيل التطوير والصيانة، يعتمد المشروع بنية **(5 مراجع أساسية + 1 خريطة هندسية موحدة)**:

| # | الوثيقة المرجعية | الغرض ونطاق الوثيقة |
| :---: | :--- | :--- |
| **1** | [PROJECT_SPEC.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md) | **المواصفات المركزية:** رؤية المنتج، هرم الأدوار، متطلبات الواجهات، نطاق MVP والميزات المؤجلة والرؤية المستقبلية. |
| **2** | [MVP_IMPLEMENTATION_PLAN.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/MVP_IMPLEMENTATION_PLAN.md) | **خطة التنفيذ العملية:** المراحل الخمس المعتمدة (P1 إلى P5)، ترتيب الاعتماديات، شروط القبول (Definition of Done)، ومصفوفة المخاطر. |
| **3** | [ARCHITECTURE.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/ARCHITECTURE.md) | **المرجع المعماري العام:** هيكل الطبقات (Feature-First)، تصنيف العمليات، ملكية البيانات ومصادر الحقيقة، والأمان وسياسات RLS. |
| **4** | [DECISIONS_LOG.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/DECISIONS_LOG.md) | **سجل القرارات التاريخية:** أرشيف القرارات المعمارية المعتمدة (D-01 إلى D-106+)، الحيثيات، والبدائل المرفوضة. |
| **5** | [AI_RULES.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/AI_RULES.md) | **ميثاق التطوير وضوابط الذكاء الاصطناعي:** القواعد الذهبية الصارمة لأي مطور أو وكيل AI لمنع التكرار وحماية النزاهة. |
| **6** | [FEATURES_MAP.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/FEATURES_MAP.md) | **الخريطة الهندسية ومصفوفة التتبع الحية:** الميزة ← الاعتماديات ← ملفات الكود ← جداول DB ← الاختبارات المؤتمتة. |

> **ملاحظة:** تم أرشفة كافة التقارير القديمة ومسودات الفحص السابقة (`FEATURE_STATUS.md`, `FUTURE_REQUIREMENTS.md`, `IMPLEMENTATION_ROADMAP.md`, `IMPLEMENTATION_GAP_REPORT.md`, `SUPABASE_VERIFICATION.md`, `CENTRAL_REQUIREMENTS_REGISTER.md`) كمراجع تاريخية للقراءة فقط، واستيعاب محتواها النشط بالكامل في الوثائق الست أعلاه.

---

## 🛠️ بيئة التشغيل والتقنيات (Tech Stack)

* **إطار العمل:** Flutter 3.x (Web / Android / iOS).
* **اللغة:** Dart 3.x.
* **الخادم السحابي:** Supabase (PostgreSQL 17.x, GoTrue Auth, Row Level Security - RLS, Storage).
* **محركات الحساب:** دوال Dart نقية (Pure Client-Side Math Engines) تعمل فورياً في المتصفح.
* **التخزين المحلي:** `SharedPreferences` معزول بمفتاح المستخدم والقلعة (`StorageScopeResolver`).
* **إدارة الحالة:** معمارية أصلية خفيفة (`ChangeNotifier`, `ValueNotifier`).
* **دعم اللغة العربية:** واجهات مصممة بالكامل من اليمين إلى اليسار (Native RTL) مع خطوط معتمدة ومطابقة لشاشات الموبايل والويب.

---

## 🚀 أوامر التطوير والتشغيل (Getting Started)

### 1. تثبيت الاعتماديات
```bash
flutter pub get
```

### 2. تشغيل الاختبارات الآلية
يحتوي المشروع على منظومة اختبارات صارمة (79 ملف اختبار، تغطي كافة المجالات بنسبة نجاح 100%):
```bash
flutter test
```

### 3. تشغيل التطبيق على الويب
```bash
flutter run -d chrome
```

### 4. الفحص البرمجي وضمان الجودة
```bash
dart analyze
```
يجب أن تكون النتيجة دائماً: `No issues found!`.

---

## 🛡️ ضوابط التطوير (AI & Developer Guidelines)
قبل تعديل أو إضافة أي ميزة:
1. راجع المجال الوظيفي المرتبط في [FEATURES_MAP.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/FEATURES_MAP.md).
2. تأكد من عدم تعارض التعديل مع [ARCHITECTURE.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/ARCHITECTURE.md).
3. التزم بميثاق العمل في [AI_RULES.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/AI_RULES.md) (قاعدة Doc-as-Code وتحديث التوثيق مع الكود).
