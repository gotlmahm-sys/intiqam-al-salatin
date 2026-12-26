-- ============================================================================
-- Migration: 20261204000002_phase2_share_grants_notifications_leaderboard.sql
-- Purpose (Phase 2 — Data Share Grants, Platform Notifications & Leaderboard):
--   1. إضافة contact_method و leaderboard_opt_in إلى public.profiles.
--   2. إنشاء data_share_grants و data_share_requests مع RLS صارمة.
--   3. إنشاء platform_notifications بالأنواع الخمسة المعتمدة.
--   4. إنشاء دالة فحص الصلاحية has_data_share_access وسياسة RLS على player_castles.
--   5. إنشاء RPC get_kingdom_leaderboard (يستبعد غير الموافقين على الترتيب).
-- ============================================================================

BEGIN;

-- 1. توسيع public.profiles
ALTER TABLE public.profiles
    ADD COLUMN IF NOT EXISTS contact_method TEXT,
    ADD COLUMN IF NOT EXISTS leaderboard_opt_in JSONB NOT NULL DEFAULT '{"enabled": false}'::jsonb;

-- 2. جدول منح صلاحيات مشاركة البيانات (data_share_grants)
CREATE TABLE IF NOT EXISTS public.data_share_grants (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    grantee_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    feature_key TEXT NOT NULL,
    access_level TEXT NOT NULL DEFAULT 'none' CHECK (access_level IN ('none', 'view', 'edit')),
    expires_at TIMESTAMPTZ,
    war_id TEXT REFERENCES public.wars(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (owner_user_id, grantee_user_id, kingdom_id, feature_key)
);

ALTER TABLE public.data_share_grants ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "dsg_owner_manage" ON public.data_share_grants;
CREATE POLICY "dsg_owner_manage" ON public.data_share_grants
FOR ALL TO authenticated
USING (owner_user_id = auth.uid())
WITH CHECK (owner_user_id = auth.uid());

DROP POLICY IF EXISTS "dsg_grantee_select" ON public.data_share_grants;
CREATE POLICY "dsg_grantee_select" ON public.data_share_grants
FOR SELECT TO authenticated
USING (grantee_user_id = auth.uid());

-- 3. جدول طلبات صلاحيات المشاركة (data_share_requests)
CREATE TABLE IF NOT EXISTS public.data_share_requests (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    requester_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    target_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    feature_key TEXT NOT NULL,
    requested_level TEXT NOT NULL DEFAULT 'view' CHECK (requested_level IN ('view', 'edit')),
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected', 'revoked')),
    war_id TEXT REFERENCES public.wars(id) ON DELETE CASCADE,
    reason TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    responded_at TIMESTAMPTZ
);

ALTER TABLE public.data_share_requests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "dsr_select_parties" ON public.data_share_requests;
CREATE POLICY "dsr_select_parties" ON public.data_share_requests
FOR SELECT TO authenticated
USING (requester_user_id = auth.uid() OR target_user_id = auth.uid());

DROP POLICY IF EXISTS "dsr_insert_requester" ON public.data_share_requests;
CREATE POLICY "dsr_insert_requester" ON public.data_share_requests
FOR INSERT TO authenticated
WITH CHECK (
    requester_user_id = auth.uid()
    AND (
        public.has_role('coordinator', kingdom_id, auth.uid())
        OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
    )
);

DROP POLICY IF EXISTS "dsr_respond_target" ON public.data_share_requests;
CREATE POLICY "dsr_respond_target" ON public.data_share_requests
FOR UPDATE TO authenticated
USING (target_user_id = auth.uid())
WITH CHECK (target_user_id = auth.uid());

-- 4. جدول الإشعارات الموحد (platform_notifications)
CREATE TABLE IF NOT EXISTS public.platform_notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    kingdom_id UUID REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    notification_type TEXT NOT NULL CHECK (
        notification_type IN (
            'permission_request',
            'permission_response',
            'update_reminder',
            'war_alert',
            'task_assignment'
        )
    ),
    title TEXT NOT NULL,
    body TEXT NOT NULL,
    payload JSONB NOT NULL DEFAULT '{}'::jsonb,
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.platform_notifications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "pn_select_own" ON public.platform_notifications;
CREATE POLICY "pn_select_own" ON public.platform_notifications
FOR SELECT TO authenticated
USING (user_id = auth.uid());

DROP POLICY IF EXISTS "pn_update_own" ON public.platform_notifications;
CREATE POLICY "pn_update_own" ON public.platform_notifications
FOR UPDATE TO authenticated
USING (user_id = auth.uid())
WITH CHECK (user_id = auth.uid());

-- 5. دالة فحص الصلاحية الممنوحة (Default Deny)
CREATE OR REPLACE FUNCTION public.has_data_share_access(
    p_owner_id UUID,
    p_feature_key TEXT,
    p_required_level TEXT DEFAULT 'view',
    p_war_id TEXT DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE sql STABLE AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.data_share_grants g
        WHERE g.owner_user_id = p_owner_id
          AND g.grantee_user_id = auth.uid()
          AND g.feature_key = p_feature_key
          AND (g.expires_at IS NULL OR g.expires_at > now())
          AND (g.war_id IS NULL OR g.war_id = p_war_id)
          AND (
              (p_required_level = 'view' AND g.access_level IN ('view', 'edit'))
              OR (p_required_level = 'edit' AND g.access_level = 'edit')
          )
    );
$$;

REVOKE ALL ON FUNCTION public.has_data_share_access(UUID, TEXT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.has_data_share_access(UUID, TEXT, TEXT, TEXT) TO authenticated;

-- تطبيق سياسة القراءة المقيدة على player_castles وفق المنح الصريح فقط
DROP POLICY IF EXISTS "player_castles_shared_grant_select" ON public.player_castles;
CREATE POLICY "player_castles_shared_grant_select" ON public.player_castles
FOR SELECT TO authenticated
USING (
    user_id = auth.uid()
    OR public.has_data_share_access(user_id, 'player_castle', 'view', NULL)
);

-- 6. RPC للترتيب (get_kingdom_leaderboard): يستبعد غير الموافقين على leaderboard_opt_in
CREATE OR REPLACE FUNCTION public.get_kingdom_leaderboard(
    p_kingdom_id UUID,
    p_metric TEXT DEFAULT 'combat_power'
)
RETURNS TABLE (
    user_id UUID,
    display_name TEXT,
    combat_power NUMERIC,
    rank_position BIGINT
)
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_caller UUID;
BEGIN
    v_caller := auth.uid();
    IF v_caller IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول لاستعراض الترتيب.';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.kingdom_memberships km
        WHERE km.kingdom_id = p_kingdom_id
          AND km.user_id = v_caller
          AND km.membership_status = 'active'
    ) AND NOT public.is_system_owner(v_caller) THEN
        RAISE EXCEPTION 'غير مصرح: الترتيب متاح لأعضاء المملكة فقط.';
    END IF;

    RETURN QUERY
    SELECT
        p.id AS user_id,
        p.display_name,
        COALESCE(MAX(pc.combat_power), 0)::NUMERIC AS combat_power,
        ROW_NUMBER() OVER (ORDER BY COALESCE(MAX(pc.combat_power), 0) DESC) AS rank_position
    FROM public.kingdom_memberships km
    JOIN public.profiles p ON p.id = km.user_id
    LEFT JOIN public.player_castles pc ON pc.user_id = p.id AND pc.kingdom_id = p_kingdom_id
    WHERE km.kingdom_id = p_kingdom_id
      AND km.membership_status = 'active'
      AND COALESCE((p.leaderboard_opt_in->>'enabled')::boolean, FALSE) = TRUE
    GROUP BY p.id, p.display_name
    ORDER BY combat_power DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.get_kingdom_leaderboard(UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_kingdom_leaderboard(UUID, TEXT) TO authenticated;

COMMIT;
