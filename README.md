# انتقام السلاطين – انتقام جديد (`intiqam_flutter`)

منصة تكتيكية وإدارية متكاملة لإدارة الحروب، تنسيق الممالك، بيانات اللاعبين، الحاسبات التكتيكية، وجداول التطوير للعبة **انتقام السلاطين**، مبنية بتقنية **Flutter Web-First** مع دعم كامل للعربية (`RTL`) والتجاوب بين الهاتف والكمبيوتر.

---

## الهوية المعتمدة للمشروع

| المكون | الاسم / المعرف المعتمد |
| :--- | :--- |
| **المشروع المحلي** | `انتقام جديد` (`intiqam_flutter`) |
| **مشروع Supabase** | `intiqamflutter` (`ojvavmvpddswjbjxhjzh`) |
| **مستودع GitHub** | [`intiqam-al-salatin`](https://github.com/gotlmahm-sys/intiqam-al-salatin) |
| **مشروع Firebase** | `intiqam-al-salatin0` |
| **رابط Firebase Preview** | https://intiqam-al-salatin0--legendary-testing-scpapfn4.web.app |

> **تنبيه استقلال:** هذا المشروع مستقل تماماً عن مشروع `Legendary`.

---

## التقنيات المستخدمة

- **الواجهة والمنصة:** Flutter 3.x / Dart 3.x (Web-First + Mobile Responsive).
- **إدارة الحالة:** `ChangeNotifier`, `ValueNotifier`, `StatefulWidget` (دون حزم حالة خارجية ثقيلة).
- **الخادم السحابي:** Supabase (PostgreSQL, GoTrue Auth, Row Level Security - RLS, Edge Functions).
- **الاستضافة التجريبية:** Firebase Hosting (`build/web`).
- **التخزين المحلي:** `SharedPreferences` معزول حسب المستخدم والمملكة (`StorageScopeResolver`).

---

## الأدوار الخمسة في MVP

1. **Owner (مالك النظام):** إدارة الممالك والتراخيص والموافقات وسجل التدقيق (معزول عن مخزون اللاعبين).
2. **Kingdom Owner (قائد المملكة):** إدارة المملكة، الأعضاء، تعيين المنسقين، وطلبات الانضمام.
3. **Coordinator (المنسق):** إدارة الحروب، الفترات، المراجعات، الجداول الديناميكية، والمجموعات.
4. **Assistant Coordinator (مساعد المنسق):** مصفوفة الحرب المقيدة بالصلاحيات المفوضة فقط.
5. **Player (اللاعب):** لوحة المتابعة، القلعة، الموارد، التسريعات، الجيش، الحاسبات، وجداول التطوير.

---

## البنية العامة للمجلدات

- `lib/` — الكود المصدري (`auth/`, `calculators/`, `coordinator/`, `core/`, `evolution/`, `features/`, `kingdom/`, `notifications/`, `owner/`, `profile/`, `rbac/`, `war/`).
- `test/` — الاختبارات المؤتمتة (`*_test.dart`).
- `docs/product/` — المواصفات المعتمدة، خطة التنفيذ، تقارير الإغلاق، وسجل نقطة التوقف.
- `.agents/` — قواعد التشغيل (`rules/task-dispatcher.md`) والمهارات المتخصصة (`skills/`).
- `supabase/` — ترحيلات قاعدة البيانات (`migrations/`) وEdge Functions.
- `scripts/` و`.githooks/` و`.github/workflows/` — فحص الأسرار والتكامل المستمر (CI).

---

## التشغيل المحلي والاختبارات والبناء

### 1. تثبيت الاعتماديات
```bash
flutter pub get
```

### 2. إعداد متغيرات البيئة (اختياري للتشغيل السحابي)
انسخ `.env.example` إلى `.env` وأدخل `SUPABASE_URL` و`SUPABASE_ANON_KEY` (يُحظر وضع `service_role` في `.env` أو كود العميل).

### 3. التشغيل المحلي في وضع المعاينة (Demo Mode)
```bash
flutter run -d chrome --dart-define=DEMO_MODE=true
```
أو عبر خادم محلي بعد البناء:
```bash
flutter build web --release --no-tree-shake-icons --dart-define=DEMO_MODE=true
```

### 4. التحليل والاختبارات
```bash
dart analyze
flutter test
node scripts/secret_scan.mjs
```

---

## المراجع والوثائق المعتمدة

- **فهرس المواصفات:** [`.project/SPEC_INDEX.md`](.project/SPEC_INDEX.md)
- **تقرير التدقيق والتصور النهائي:** [`docs/product/FINAL_PRODUCT_UX_ARCHITECTURE_AUDIT.md`](docs/product/FINAL_PRODUCT_UX_ARCHITECTURE_AUDIT.md)
- **خطة التنفيذ الشاملة:** [`docs/product/IMPLEMENTATION_PLAN.md`](docs/product/IMPLEMENTATION_PLAN.md)
- **سجل نقطة التوقف:** [`docs/product/PREVIEW_CHECKPOINT_2026_12_26.md`](docs/product/PREVIEW_CHECKPOINT_2026_12_26.md)
- **تقرير إغلاق المجموعة 1:** [`docs/product/FINAL_PRODUCT_GROUP_1_REPORT.md`](docs/product/FINAL_PRODUCT_GROUP_1_REPORT.md)
- **نظام العمل الدائم مع GitHub:** [`docs/product/GITHUB_WORKFLOW.md`](docs/product/GITHUB_WORKFLOW.md)
- **المهارات والتوجيه:** [`.agents/rules/task-dispatcher.md`](.agents/rules/task-dispatcher.md)

---

## الحالة الحالية والمرحلة التالية

- **الحالة الحالية:** تم إغلاق **المجموعة الأولى (Group 1 of 4)** (نظام التصميم، تجربة اللاعب، الحاسبات، وجداول التطوير) ونشرها على Firebase Preview (`33acd312c9c0622a`).
- **المرحلة التالية:** مراجعة صاحب المشروع للنسخة المنشورة ثم الانتقال إلى **المجموعة الثانية** (منظومة Owner / Kingdom Owner / Coordinator / Assistant).

---

## القيود الأمنية

- يُمنع رفع أي مفاتيح `service_role` أو كلمات مرور قواعد البيانات أو ملفات `.env` أو شهادات التوقيع.
- يعتمد الأمان الحقيقي على **Supabase Auth + RLS + Backend Validation** وليس على مفاتيح العميل العامة.
- لا يتم النشر إلى Production أو تعديل Live Supabase تلقائياً من CI.
