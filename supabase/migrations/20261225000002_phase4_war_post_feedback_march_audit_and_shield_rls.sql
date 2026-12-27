-- Forward-only Migration: Phase 4 (Post-War Feedback & Anonymity RLS, March Audit Logs, Live Shield/Anti-Spy Ranking)
-- Date: 2026-12-25
-- Note: Forward-only only. Do NOT edit or delete previous migrations.

BEGIN;

-- 1. جدول ملاحظات واعتراضات ما بعد الحرب
CREATE TABLE IF NOT EXISTS public.war_post_feedback (
  id TEXT PRIMARY KEY,
  war_id TEXT NOT NULL,
  kingdom_id UUID,
  kingdom_number INTEGER NOT NULL,
  category TEXT NOT NULL CHECK (category IN ('note', 'objection')),
  content TEXT NOT NULL,
  is_anonymous BOOLEAN NOT NULL DEFAULT FALSE,
  author_user_id UUID NOT NULL,
  submitted_at_utc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  review_status TEXT NOT NULL DEFAULT 'pending' CHECK (review_status IN ('pending', 'reviewed', 'resolved')),
  reviewer_user_id UUID,
  reviewer_note TEXT,
  reviewed_at_utc TIMESTAMPTZ
);

ALTER TABLE public.war_post_feedback ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS phase4_feedback_owner_isolation ON public.war_post_feedback;
CREATE POLICY phase4_feedback_owner_isolation
  ON public.war_post_feedback
  AS RESTRICTIVE
  FOR ALL
  USING (
    NOT EXISTS (
      SELECT 1 FROM public.user_roles ur
      WHERE ur.user_id = auth.uid()
        AND ur.role = 'owner'
    )
  );

DROP POLICY IF EXISTS phase4_feedback_insert_own ON public.war_post_feedback;
CREATE POLICY phase4_feedback_insert_own
  ON public.war_post_feedback
  FOR INSERT
  WITH CHECK (
    author_user_id = auth.uid()
  );

DROP POLICY IF EXISTS phase4_feedback_select_scoped ON public.war_post_feedback;
CREATE POLICY phase4_feedback_select_scoped
  ON public.war_post_feedback
  FOR SELECT
  USING (
    author_user_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM public.kingdom_memberships km
      WHERE km.user_id = auth.uid()
        AND km.kingdom_id = war_post_feedback.kingdom_id
        AND km.membership_status = 'active'
        AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id=km.user_id AND ur.scope_kingdom_id=km.kingdom_id AND (ur.expires_at IS NULL OR ur.expires_at>now()) AND ur.role IN ('coordinator', 'kingdom_owner', 'assistant_coordinator'))
    )
  );

DROP POLICY IF EXISTS phase4_feedback_review_update ON public.war_post_feedback;
CREATE POLICY phase4_feedback_review_update
  ON public.war_post_feedback
  FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM public.kingdom_memberships km
      WHERE km.user_id = auth.uid()
        AND km.kingdom_id = war_post_feedback.kingdom_id
        AND km.membership_status = 'active'
        AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id=km.user_id AND ur.scope_kingdom_id=km.kingdom_id AND (ur.expires_at IS NULL OR ur.expires_at>now()) AND ur.role IN ('coordinator', 'kingdom_owner', 'assistant_coordinator'))
    )
  );

-- عرض آمن يحجب هوية صاحب الملاحظة المجهولة عن غير الكاتب نفسه
CREATE OR REPLACE VIEW public.war_post_feedback_safe
WITH (security_invoker = true) AS
SELECT
  id,
  war_id,
  kingdom_id,
  kingdom_number,
  category,
  content,
  is_anonymous,
  CASE
    WHEN is_anonymous AND author_user_id <> auth.uid() THEN NULL
    ELSE author_user_id
  END AS visible_author_user_id,
  submitted_at_utc,
  review_status,
  reviewer_user_id,
  reviewer_note,
  reviewed_at_utc
FROM public.war_post_feedback;

-- 2. سجل تدقيق تعديلات عدادات مسيرات الخصم والحشد
CREATE TABLE IF NOT EXISTS public.war_march_audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  march_id TEXT NOT NULL,
  war_id TEXT NOT NULL,
  kingdom_id UUID,
  actor_user_id UUID NOT NULL,
  action TEXT NOT NULL,
  previous_duration_seconds INTEGER NOT NULL,
  new_duration_seconds INTEGER NOT NULL,
  previous_arrival_utc TIMESTAMPTZ NOT NULL,
  new_arrival_utc TIMESTAMPTZ NOT NULL,
  edited_at_utc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.war_march_audit_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS phase4_march_audit_owner_isolation ON public.war_march_audit_logs;
CREATE POLICY phase4_march_audit_owner_isolation
  ON public.war_march_audit_logs
  AS RESTRICTIVE
  FOR ALL
  USING (
    NOT EXISTS (
      SELECT 1 FROM public.user_roles ur
      WHERE ur.user_id = auth.uid()
        AND ur.role = 'owner'
    )
  );

DROP POLICY IF EXISTS phase4_march_audit_select_kingdom ON public.war_march_audit_logs;
CREATE POLICY phase4_march_audit_select_kingdom
  ON public.war_march_audit_logs
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.kingdom_memberships km
      WHERE km.user_id = auth.uid()
        AND km.kingdom_id = war_march_audit_logs.kingdom_id
        AND km.membership_status = 'active'
    )
  );

COMMIT;
