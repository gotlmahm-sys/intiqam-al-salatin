---
name: auth-rbac-and-rls-security
description: >-
  Use when working on authentication, session lifecycle, role-based or permission-based
  access control (Owner, Kingdom Owner, Coordinator, Assistant Coordinator, Player,
  Temporary/External), multi-tenant kingdom isolation, Supabase RLS policies,
  rate limiting, audit logging, or security reviews.
---

# الهوية والأمان والصلاحيات وعزل الممالك (Auth, RBAC & RLS Security)

- **اسم التخصص:** المصادقة، إدارة الجلسات، الصلاحيات، عزل الممالك، سياسات RLS، وأمن التطبيق.
- **نطاق المسؤولية:** GoTrue Auth، دورة حياة الجلسة (تجديد كل 12 ساعة)، هرم الأدوار (7+1)، صلاحيات مساعد المنسق المقيدة بالمجموعات والميزات، عزل الممالك (`Multi-Tenant Isolation`)، سياسات RLS، محدد المعدل (`Rate Limiting`)، وسجل التدقيق (`security_audit_log`).
- **متى يُستدعى:** عند أي تعديل في الصلاحيات، تسجيل الدخول، الدعوات، عزل الممالك، خصوصية اللاعب (`is_privacy_enabled`)، أو كشف بيانات جديدة في الواجهة أو الخادم.
- **متى لا يُستدعى:** في الحسابات الرياضية المحلية البحتة التي لا تمس بيانات مستخدمين آخرين.
- **المدخلات المطلوبة:** الدور الفاعل، المورد المطلوب، سياق المملكة (`kingdom_id`)، نوع العملية (قراءة/كتابة/اعتماد).
- **الوثائق المركزية للقراءة:** `.project/SPEC_INDEX.md` (بند 5، 14–18)، `ARCHITECTURE.md` (§4، §8)، `DECISIONS_LOG.md` (D-41..D-61).
- **خطوات العمل:**
  1. **لا ثقة بالعميل (`D-18`, `D-45`, `D-114`):** إخفاء زر UI ليس أماناً؛ يجب فرض الصلاحية في `RLS` و`resolveAuthoritativeWarRole()` بالاعتماد على `auth.uid()` و`kingdom_id` المخزن في الصف.
  2. **قاعدة `Default Deny`:** رفض الوصول افتراضياً؛ حظر أي شرط `OR kingdom_id IS NULL`؛ تقييد `assistant_coordinator` بالمجموعات والميزات والأعمدة المفوضة فقط مع فحص `expires_at > now()`.
  3. **العزل الإداري:** `Owner` يدير النظام والترخيص والجداول العامة، ويُحظر عليه الاطلاع على مخزون قلاع اللاعبين الخاص.
  4. **الأسرار:** حظر `SERVICE_ROLE_KEY` أو أي مفاتيح سرية في كود العميل (`AI_RULES.md` قاعدة 6).
  5. **التدقيق:** تسجيل العمليات الحساسة (اعتماد/رفض، تعديل صلاحيات، تسوية) في `security_audit_log`.
- **معايير القبول والاختبارات:** اختبارات عزل الأدوار والممالك، اختبارات عدم تسريب البيانات عبر المجموعات/الممالك، والتحقق من عدم الاعتماد على `callerRole` من العميل.
- **التنسيق مع:** `supabase-postgres-and-data`, `testing-and-quality-gates`, `data-tables-and-custom-templates`.
- **المراجع الموثوقة:** `supabase/agent-skills` (`supabase` + `security-rls`), `github/awesome-copilot` (`supabase-rls-policies`), `ARCHITECTURE.md` (§4).
