---
name: flutter-architecture-and-state
description: >-
  Use when writing, refactoring, or organizing Flutter Dart code, pure calculation engines,
  state management (ChangeNotifier/ValueNotifier), navigation, or local partitioned storage
  (StorageScopeResolver) in انتقام السلاطين.
---

# معمارية Flutter وإدارة الحالة (Flutter Architecture & State)

- **اسم التخصص:** هندسة تطبيق Flutter، فصل الطبقات، محركات الحساب النقية، إدارة الحالة، والتنقل.
- **نطاق المسؤولية:** بنية `Feature-First`، عزل `Presentation` عن `Services` (Pure Dart) عن `Repositories`، إدارة الحالة الخفيفة (`ChangeNotifier`, `ValueNotifier`, `StatefulWidget`)، التنقل (`IndexedStack`, `NavigationRestoreService`)، وعزل التخزين المحلي (`StorageScopeResolver`).
- **متى يُستدعى:** عند إنشاء أو تعديل كود Dart في `lib/`، إضافة ميزة أو حاسبة أو خدمة، أو إصلاح أخطاء الحالة والتنقل.
- **متى لا يُستدعى:** في تعديلات SQL/RLS البحتة أو التوثيق الصرف.
- **المدخلات المطلوبة:** الميزة المستهدفة، تدفق البيانات، هل العملية محلية أم سحابية (تصنيف المستويات الثلاثة في `ARCHITECTURE.md` §2).
- **الوثائق المركزية للقراءة:** `.project/SPEC_INDEX.md` (بند 10، 11، 13)، `ARCHITECTURE.md` (§2, §3)، `AI_RULES.md` (قواعد 3، 4).
- **خطوات العمل:**
  1. الالتزام بمجلدات الميزة: `models/`, `services/`, `repositories/`, `screens/`, `widgets/`.
  2. **حظر تام:** عدم استدعاء `SupabaseClient` أو كتابة معادلات حسابية داخل `Widget`، وعدم استيراد `BuildContext` داخل `services/` أو `repositories/`.
  3. **إدارة الحالة المعتمدة:** استخدام `ChangeNotifier` / `ValueNotifier` فقط — يُحظر إدخال Riverpod أو Bloc أو GetIt أو `pubspec.yaml` dependencies جديدة دون موافقة.
  4. استخدام `StorageScopeResolver` لأي تخزين محلي في `SharedPreferences` لضمان عزل المستخدم (`userId`) والمملكة (`kingdomNumber`).
  5. في الحاسبات: الحفاظ على نقاء المحرك (`Pure Functions`) وسرعة الاستجابة الفورية دون شبكة.
- **معايير القبول والاختبارات:** `dart analyze` = `0 issues`، اختبارات Unit للمحركات والخدمات، واختبارات عزل التخزين عند تبديل الحساب/المملكة.
- **التنسيق مع:** `supabase-postgres-and-data`, `testing-and-quality-gates`, `ui-ux-design-system`.
- **المراجع الموثوقة:** `ARCHITECTURE.md` (§3)، ومبادئ DAG وفصل الطبقات من `zakariaf/Flutter-Skills` (مكيفة بدون Riverpod).
