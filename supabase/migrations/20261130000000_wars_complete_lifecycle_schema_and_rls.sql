-- ==============================================================================
-- 20261130000000_wars_complete_lifecycle_schema_and_rls.sql
-- Migration محلية: استكمال مخطط دورة الحرب الكاملة ومنع التكرار وتدقيق المراجعات
-- الترتيب: يُطبّق بعد 20261129000000 و 20261129000001
-- المخاطر: إضافات أعمدة وقيود/فهارس غير مدمرة (IF NOT EXISTS). يجب التحقق قبل التطبيق
--         من عدم وجود تكرارات سابقة في (war_id, player_id) بجدول war_participants.
-- تنبيه أمني: ملف محلي جاهز للمراجعة، ولا يُطبق على Supabase الحي دون موافقة صريحة.
-- ==============================================================================

BEGIN;

-- 1. استكمال أعمدة التسوية والأرشفة ورقم المملكة على public.wars
ALTER TABLE public.wars
    ADD COLUMN IF NOT EXISTS kingdom_number INT,
    ADD COLUMN IF NOT EXISTS is_settled BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS settlement_id TEXT,
    ADD COLUMN IF NOT EXISTS settled_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS settled_by TEXT,
    ADD COLUMN IF NOT EXISTS archived_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_wars_kingdom_status
    ON public.wars(kingdom_id, status);

CREATE INDEX IF NOT EXISTS idx_wars_kingdom_number
    ON public.wars(kingdom_number);

-- 2. استكمال قيود الفترات الزمنية وإتاحة الإغلاق الإداري الصريح للفترة
ALTER TABLE public.war_intervals
    ADD COLUMN IF NOT EXISTS manual_status TEXT,
    ADD COLUMN IF NOT EXISTS closed_by TEXT,
    ADD COLUMN IF NOT EXISTS closed_at TIMESTAMPTZ;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'uq_war_intervals_war_num'
    ) THEN
        ALTER TABLE public.war_intervals
            ADD CONSTRAINT uq_war_intervals_war_num UNIQUE (war_id, interval_number);
    END IF;
END $$;

-- 3. منع تكرار نفس اللاعب داخل نفس المعركة
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'uq_war_participants_war_player'
    ) THEN
        ALTER TABLE public.war_participants
            ADD CONSTRAINT uq_war_participants_war_player UNIQUE (war_id, player_id);
    END IF;
END $$;

-- 4. استكمال أعمدة دورة مراجعة الإدخالات ومنع التكرار والعزل على public.war_entries
ALTER TABLE public.war_entries
    ADD COLUMN IF NOT EXISTS review_status TEXT NOT NULL DEFAULT 'submitted',
    ADD COLUMN IF NOT EXISTS rejected_by TEXT,
    ADD COLUMN IF NOT EXISTS rejected_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS rejection_reason TEXT,
    ADD COLUMN IF NOT EXISTS idempotency_key TEXT,
    ADD COLUMN IF NOT EXISTS entered_on_behalf BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS entered_by_user_id TEXT,
    ADD COLUMN IF NOT EXISTS kingdom_id UUID REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    ADD COLUMN IF NOT EXISTS kingdom_number INT,
    ADD COLUMN IF NOT EXISTS conflict_log JSONB,
    ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_war_entries_review_status'
    ) THEN
        ALTER TABLE public.war_entries
            ADD CONSTRAINT chk_war_entries_review_status
            CHECK (review_status IN ('draft', 'submitted', 'pendingReview', 'approved', 'rejected', 'needsCorrection'));
    END IF;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS uq_war_entries_idempotency
    ON public.war_entries(war_id, idempotency_key)
    WHERE idempotency_key IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_war_entries_war_interval_player
    ON public.war_entries(war_id, interval_id, player_id, recorded_at DESC);

CREATE INDEX IF NOT EXISTS idx_war_entries_review_status
    ON public.war_entries(war_id, review_status);

-- 5. جدول سجل تدقيق عمليات المنسق والمساعدين في الحروب (Append-Only Audit)
CREATE TABLE IF NOT EXISTS public.coordinator_audit_logs (
    id TEXT PRIMARY KEY,
    war_id TEXT NOT NULL REFERENCES public.wars(id) ON DELETE CASCADE,
    actor_id TEXT NOT NULL,
    actor_role TEXT NOT NULL,
    action TEXT NOT NULL,
    details TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);

CREATE INDEX IF NOT EXISTS idx_coordinator_audit_logs_war_time
    ON public.coordinator_audit_logs(war_id, created_at DESC);

ALTER TABLE public.coordinator_audit_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "coordinator_audit_logs_select" ON public.coordinator_audit_logs;
CREATE POLICY "coordinator_audit_logs_select" ON public.coordinator_audit_logs
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.coordinator_audit_logs.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR public.has_role('assistant', w.kingdom_id, auth.uid())
              OR public.is_system_owner(auth.uid())
          )
    )
);

DROP POLICY IF EXISTS "coordinator_audit_logs_insert" ON public.coordinator_audit_logs;
CREATE POLICY "coordinator_audit_logs_insert" ON public.coordinator_audit_logs
FOR INSERT TO authenticated
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.coordinator_audit_logs.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR public.has_role('assistant', w.kingdom_id, auth.uid())
          )
    )
);

-- 6. حصر تعديل war_entries ومنع التعديل بعد الاعتماد أو التسوية من اللاعب
DROP POLICY IF EXISTS "war_entries_player_insert_own" ON public.war_entries;
CREATE POLICY "war_entries_player_insert_own" ON public.war_entries
FOR INSERT TO authenticated
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_entries.war_id
          AND w.kingdom_id IS NOT NULL
          AND w.status = 'active'
          AND w.is_settled = FALSE
          AND EXISTS (
              SELECT 1 FROM public.kingdom_memberships km
              WHERE km.kingdom_id = w.kingdom_id
                AND km.user_id = auth.uid()
                AND km.membership_status IN ('active', 'approved')
          )
    )
    AND review_status IN ('draft', 'submitted', 'pendingReview')
    AND is_approved = FALSE
);

COMMIT;
