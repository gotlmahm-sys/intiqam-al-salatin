---
name: product-requirements-and-change
description: >-
  Use when defining or modifying product requirements, user stories, acceptance criteria,
  business rules, feature scope, change impact analysis, or updating project documentation
  (FEATURES_MAP.md, DECISIONS_LOG.md, FEATURE_WORKFLOW_REGISTRY.md) in انتقام السلاطين.
---

# هندسة المنتج والمتطلبات وإدارة التغيير (Product Requirements & Change Management)

- **اسم التخصص:** هندسة المنتج والمتطلبات، تحليل أثر التغيير، وحوكمة التوثيق.
- **نطاق المسؤولية:** صياغة المتطلبات الوظيفية وغير الوظيفية، قصص المستخدم، معايير القبول، تحليل أثر التغيير (`Change Impact Analysis`)، ربط الاعتماديات، وتحديث الوثائق المتأثرة وفق مبدأ Doc-as-Code.
- **متى يُستدعى:** عند تصميم ميزة جديدة، تعديل قاعدة عمل، فحص تعارض متطلبات، أو تحليل أثر تغيير على بقية النظام.
- **متى لا يُستدعى:** في الإصلاحات البرمجية البحتة المعزولة (مثل إصلاح خطأ تنسيق أو استعلام بطيء) ما لم يتغير سلوك المنتج أو قواعد العمل.
- **المدخلات المطلوبة:** طلب المستخدم، نطاق الميزة، الأدوار المعنية.
- **الوثائق المركزية للقراءة (حسب الحاجة فقط):**
  - `.project/SPEC_INDEX.md` (أولاً)
  - الأقسام المرتبطة بالمهمة فقط من `docs/product/INTIQAM_PRODUCT_MASTER_SPEC.md` (المرجع المركزي الدائم للمنتج وتجربة المستخدم)
  - القسم المرتبط في `PROJECT_SPEC.md` و`FEATURES_MAP.md`
  - `.project/CHANGE_IMPACT_MAP.md` و`.project/OPEN_DECISIONS.md`
- **خطوات العمل:**
  1. تصنيف الطلب مقابل حالة الميزة في `PROJECT_SPEC.md` (Implemented / Planned / Deferred).
  2. استخراج قواعد العمل والاعتماديات من `docs/architecture/FEATURE_WORKFLOW_REGISTRY.md`.
  3. تنفيذ تحليل أثر التغيير عبر `.project/CHANGE_IMPACT_MAP.md` قبل البدء بالتنفيذ.
  4. إذا وُجد قرار منتج غير محسوم أو تعارض مع قرار معتمد: توثيق البند في `.project/OPEN_DECISIONS.md` والتوقف عند نقطة القرار دون اختراع قاعدة بديلة (`AI_RULES.md` قاعدة 11).
  5. بعد التنفيذ: تحديث الوثائق المتأثرة فقط (`FEATURES_MAP.md`, `DECISIONS_LOG.md`).
- **معايير الجودة والقبول:** عدم وجود تعارض مع قرارات `DECISIONS_LOG.md`، وضوح معايير القبول لكل دور، وتحديث خريطة التتبع دون تكرار.
- **الاختبارات المطلوبة:** مراجعة تغطية معايير القبول مقابل حالات الاختبار المقترحة.
- **التنسيق مع:** جميع التخصصات (نقطة البداية والنهاية لتدفق العمل).
- **المراجع الموثوقة:** `AI_RULES.md`, `PROJECT_SPEC.md`, `DECISIONS_LOG.md`.
