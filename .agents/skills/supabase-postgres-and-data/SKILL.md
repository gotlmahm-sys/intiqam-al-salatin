---
name: supabase-postgres-and-data
description: >-
  Use when designing PostgreSQL tables, relationships, constraints, indexes, JSONB schemas,
  RPC functions, transactions, local draft SQL migrations in supabase/migrations/,
  or optimizing database queries and backups for انتقام السلاطين.
---

# هندسة قاعدة البيانات وSupabase/PostgreSQL (Database & Supabase Engineering)

- **اسم التخصص:** معمارية قاعدة البيانات، PostgreSQL 17، استعلامات Supabase، وسلامة البيانات.
- **نطاق المسؤولية:** تصميم الجداول والعلاقات والقيود، الفهارس (Partial/Composite Indexes)، بنية JSONB، دوال RPC والـ Transactions، إعداد مسودات الـ Migrations محلياً، القفل التفاؤلي (`revision_version`)، ومعايير النسخ الاحتياطي والاسترداد.
- **متى يُستدعى:** عند إضافة/تعديل جداول أو أعمدة أو استعلامات أو RPCs أو معالجة بطء قاعدة البيانات أو توافق البيانات.
- **متى لا يُستدعى:** في المهام المحلية النقية (مثل حاسبات Dart النقية أو تعديلات UI البصرية).
- **المدخلات المطلوبة:** الكيانات، العلاقات، أحجام البيانات، متطلبات التزامن، قواعد الترحيل.
- **الوثائق المركزية للقراءة:** `.project/SPEC_INDEX.md` (بند 12، 13، 26)، `ARCHITECTURE.md` (§2، §6، §7)، `AI_RULES.md` (قاعدة 5).
- **خطوات العمل:**
  1. **قاعدة الحماية الصارمة (`AI_RULES.md` قاعدة 5):** يُحظر تطبيق migrations أو تعديل قاعدة البيانات الحية مباشرة؛ تُكتب المسودات في `supabase/migrations/` وتُعرض على المالك للاعتماد.
  2. فرض توقيت الخادم الموحد `TIMESTAMPTZ` (UTC/GMT) لجميع الفترات وسجلات التدقيق (`D-20`).
  3. استخدام مفاتيح منع التكرار (`idempotency_key` UUID) والقفل التفاؤلي (`revision_version`) في العمليات الحساسة (`D-21`, `D-55`).
  4. تجنب N+1 Queries واستخدام Pagination (`limit/offset` أو `keyset`) وفهارس `kingdom_id` و`user_id` و`war_id`.
  5. عند استخدام Views: فرض `WITH (security_invoker = true)` حتى لا تتجاوز سياسات RLS.
- **معايير القبول والاختبارات:** مراجعة خطة التنفيذ/الفهارس، واختبارات التكامل والتحقق من القيود والتزامن.
- **التنسيق مع:** `auth-rbac-and-rls-security`, `data-tables-and-custom-templates`, `performance-and-operations`.
- **المراجع الموثوقة:** `supabase/agent-skills` (`supabase-postgres-best-practices` — Verified), PostgreSQL 17 Docs.
