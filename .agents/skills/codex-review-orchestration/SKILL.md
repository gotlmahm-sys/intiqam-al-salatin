---
name: codex-review-orchestration
description: >-
  Use when coordinating sequential execution and independent review between
  Antigravity (sole implementer) and Codex (independent reviewer) across
  sessions in انتقام جديد, managing session lifecycle, context budget,
  and review gates.
---

# تنسيق التنفيذ والمراجعة المستقلة (Antigravity + Codex Orchestration)

- **المرجع المركزي:** `docs/product/EXECUTION_STATE.md` (يكتبه Antigravity) و`docs/product/reviews/REVIEW_STATE.md` + `docs/product/reviews/SESSION_XX.md` (يكتبه Codex).
- **تتبع المتطلبات وحل التعارضات:** يُفوّض بالكامل إلى مهارة `product-requirements-and-change` مع `.project/SPEC_INDEX.md` و`docs/PLAYER_WORKSPACE_REQUIREMENTS.md` دون تكرار.

## 1. فصل المسؤوليات (Write Ownership)
- **Antigravity (المنفذ الوحيد للكود):** يعدل الكود، الاختبارات، `docs/PLAYER_WORKSPACE_REQUIREMENTS.md`، و`docs/product/EXECUTION_STATE.md` فقط. لا يكتب قرارات الاعتماد.
- **Codex (المراجع المستقل):** يراجع نطاق الـ Commits للجلسة، ويكتب قرار المراجعة في `docs/product/reviews/REVIEW_STATE.md` و`docs/product/reviews/SESSION_XX.md` فقط. لا يعدل كود التطبيق مباشرة.

## 2. دورة حياة الجلسة (Session Lifecycle)
1. قراءة `docs/product/EXECUTION_STATE.md` و`docs/product/reviews/REVIEW_STATE.md` لتحديد الجلسة النشطة وأي ملاحظات معلقة.
2. قراءة متطلبات الجلسة النشطة فقط من `docs/PLAYER_WORKSPACE_REQUIREMENTS.md` واستدعاء المهارات التخصصية المطلوبة فقط.
3. تنفيذ المتطلبات + تشغيل الاختبارات المتأثرة + `dart analyze` + فحص الأسرار (`node scripts/secret_scan.mjs`).
4. تحديث `EXECUTION_STATE.md` بنطاق الـ Commits (`<base>..<head>`) والمزامنة مع `origin/main`.
5. استدعاء Codex لمراجعة النسخة المستقرة وإصدار أحد القرارات:
   - `APPROVED` -> الانتقال للجلسة التالية.
   - `APPROVED_WITH_NOTES` -> تسجيل الملاحظات والانتقال للجلسة التالية.
   - `FIX_REQUIRED` -> معالجة الموانع المؤكدة فقط وطلب مراجعة الإصلاحات.
   - `BLOCKED` -> بعد جولتي إصلاح غير ناجحتين لنفس المانع، التوقف وطلب تدخل المالك.

## 3. إدارة السياق والاستهلاك (Context & Credit Budget)
- لا تعِد فحص المشروع بالكامل في كل جلسة؛ اقرأ فقط ملفات الجلسة النشطة ونطاق التغييرات.
- عند اقتراب نفاد السياق أو الحد، احفظ نقطة الاستئناف في `EXECUTION_STATE.md` وتوقف بأمان دون ادعاء الاكتمال.
- لا تفترض إمكانية فتح جلسات جديدة تلقائياً ما لم يتم التحقق من الأداة فعلياً.
