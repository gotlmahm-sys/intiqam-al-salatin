---
name: performance-and-operations
description: >-
  Use when diagnosing or optimizing Flutter Web rendering performance, large list/table
  scrolling, database query latency, caching (BootstrapContextService), observability,
  CI/CD, or Firebase Hosting build/release workflows in انتقام السلاطين.
---

# الأداء والتشغيل والنشر (Performance & Operations)

- **اسم التخصص:** هندسة الأداء (Flutter Web + PostgreSQL)، التخزين المؤقت، المراقبة، وعمليات النشر.
- **نطاق المسؤولية:** تحسين سرعة الشاشات والجداول الكبيرة، تقليل إعادة بناء الـ Widgets، التحميل الكسول والـ Pagination، استراتيجية التخزين المؤقت (`BootstrapContextService`)، مراقبة الأخطاء، وبناء ونشر `build/web` على Firebase Hosting.
- **متى يُستدعى:** عند شكاوى البطء، تحسين شاشات كثيفة السجلات، تعديل آلية التحميل الأولي، أو التحضير للنشر.
- **متى لا يُستدعى:** في المهام البسيطة أو تعديلات النصوص والقواعد التي لا تؤثر على الأداء أو التشغيل.
- **المدخلات المطلوبة:** الشاشة أو الاستعلام البطيء، حجم البيانات المستهدف، قيود الاستضافة (`firebase.json`).
- **الوثائق المركزية للقراءة:** `.project/SPEC_INDEX.md` (بند 24، 25)، `firebase.json`، `AI_RULES.md` (قاعدة 5).
- **خطوات العمل:**
  1. في Flutter: استخدام `ListView.builder` / `TwoDimensionalScrollView` / `const` widgets، وفصل `ValueNotifier` لتقليل نطاق `setState`.
  2. في البيانات: اعتماد Pagination أو التحميل التدريجي عبر `BootstrapContextService` بدلاً من جلب كل سجلات المملكة دفعة واحدة.
  3. في الاستعلامات: فحص الفهارس وعدد الاستعلامات (منع N+1) وتطبيق `supabase-postgres-best-practices`.
  4. **قاعدة النشر (`AI_RULES.md` قاعدة 5):** يُحظر تنفيذ `firebase deploy` على Production أو تعديل `firebase.json` إلا بأمر صريح ومستقل من المالك.
  5. **المزامنة الدائمة مع GitHub:** عند إغلاق أي مهمة تنفيذية معتمدة، يُطبّق [`docs/product/GITHUB_WORKFLOW.md`](../../../docs/product/GITHUB_WORKFLOW.md) (تشغيل `node scripts/secret_scan.mjs`، `dart analyze`، `flutter test`، مراجعة `git diff`، ثم `git commit` و`git push origin main`).
- **معايير القبول والاختبارات:** قياس زمن الاستجابة أو عدد عمليات البناء/الاستعلام قبل وبعد التحسين، واجتياز `flutter test`.
- **التنسيق مع:** `supabase-postgres-and-data`, `data-tables-and-custom-templates`, `flutter-architecture-and-state`.
- **المراجع الموثوقة:** `supabase-postgres-best-practices` (Query & Connection categories), Flutter Web Performance Best Practices.
