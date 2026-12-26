---
name: testing-and-quality-gates
description: >-
  Use when writing, updating, or running unit, widget, integration, E2E, RTL,
  responsive, RLS/permission, data table, or template validation tests, or when
  performing final pre-completion verification (dart analyze and flutter test).
---

# الاختبارات وضمان الجودة (Testing & Quality Gates)

- **اسم التخصص:** استراتيجية الاختبارات المؤتمتة وبوابات القبول الهندسية.
- **نطاق المسؤولية:** اختبارات Unit (للمحركات والخدمات)، اختبارات Widget (للواجهات، RTL، Responsive، الحالات الخمس)، اختبارات التكامل وE2E، اختبارات الصلاحيات وعزل RLS، اختبارات الجداول والقوالب والبيانات الكبيرة، والتحقق النهائي بالأدلة.
- **متى يُستدعى:** في كل مهمة تنفيذية أو إصلاحية (مكون إلزامي في نهاية كل مهمة برمجية).
- **متى لا يُستدعى:** في المهام التوثيقية الصرفة التي لا تمس أي كود أو اختبارات.
- **المدخلات المطلوبة:** الملفات المعدلة، معايير القبول، قائمة الاختبارات المتأثرة من `.project/CHANGE_IMPACT_MAP.md`.
- **الوثائق المركزية للقراءة:** `.project/SPEC_INDEX.md` (بند 23)، `.project/QUALITY_GATES.md`، `ARCHITECTURE.md` (§9)، `AI_RULES.md` (قواعد 8، 9).
- **خطوات العمل:**
  1. كتابة اختبارات تغطي: المسار السعيد، الحالات الحدية (`null` مقابل `0` مقابل `inherited`، القيم السالبة/المتجاوزة)، رفض الصلاحيات (`UnauthorizedOperationException`)، وتبديل الحساب/المملكة.
  2. للجداول والواجهات: اختبار مقاسي Desktop (`1280x800`) وMobile (`360x800`) مع `TextDirection.rtl`.
  3. تشغيل `dart analyze` والتأكد من `0 issues`.
  4. تشغيل `flutter test` على الملفات المرتبطة (أو كامل الحزمة عند تعديل ملفات مشتركة) بعد **آخر تعديل**، وتوثيق الأرقام الفعلية فقط.
- **معايير القبول:** نجاح 100% دون تخطي اختبارات (`skip`) ودون تخفيف التأكيدات (`assertions`).
- **التنسيق مع:** جميع التخصصات التقنية قبل إغلاق أي مهمة.
- **المراجع الموثوقة:** `ARCHITECTURE.md` (§9)، انضباط الاختبارات من `zakariaf/Flutter-Skills` (مكيف بدون Riverpod).
