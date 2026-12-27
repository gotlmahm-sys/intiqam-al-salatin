-- ============================================================================
-- Phase 3B Forward-Only Security Hardening & War/Catalog Contracts (NO LIVE RUN)
-- ============================================================================

-- 1. Fix player_inv_coord_granted_read (grantee, revoked_at, explicit_deny, active membership, owner isolated)
DROP POLICY IF EXISTS player_inv_coord_granted_read ON public.player_inventory_entries;
CREATE POLICY player_inv_coord_granted_read ON public.player_inventory_entries
    FOR SELECT TO authenticated
    USING (
        NOT public.is_system_owner(auth.uid())
        AND (
            public.has_role('coordinator', kingdom_id, auth.uid())
            OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
        )
        AND EXISTS (
            SELECT 1 FROM public.kingdom_memberships km
            WHERE km.kingdom_id = player_inventory_entries.kingdom_id
              AND km.user_id = auth.uid()
              AND km.membership_status = 'active'
        )
        AND EXISTS (
            SELECT 1 FROM public.data_share_grants g
            WHERE g.owner_user_id = player_inventory_entries.user_id
              AND g.grantee_user_id = auth.uid()
              AND g.kingdom_id = player_inventory_entries.kingdom_id
              AND g.feature_key = 'player_inventory'
              AND g.can_view = true
              AND g.revoked_at IS NULL
              AND g.explicit_deny = false
              AND (g.expires_at IS NULL OR g.expires_at > timezone('utc', now()))
        )
    );

-- 2. Harden player_audit_insert_verified (active membership + owner isolated + no spoofing)
DROP POLICY IF EXISTS player_audit_insert_verified ON public.player_data_audit_log;
CREATE POLICY player_audit_insert_verified ON public.player_data_audit_log
    FOR INSERT TO authenticated
    WITH CHECK (
        actor_user_id = auth.uid()
        AND NOT public.is_system_owner(auth.uid())
        AND EXISTS (
            SELECT 1 FROM public.kingdom_memberships km
            WHERE km.kingdom_id = player_data_audit_log.kingdom_id
              AND km.user_id = auth.uid()
              AND km.membership_status = 'active'
        )
        AND (
            target_user_id = auth.uid()
            OR public.has_role('coordinator', kingdom_id, auth.uid())
        )
    );

-- 3. Upgrade get_unified_leaderboard_scoped (DENSE_RANK, active membership, owner isolated, opted_in_count)
DROP FUNCTION IF EXISTS public.get_unified_leaderboard_scoped(UUID, TEXT, BOOLEAN);
CREATE OR REPLACE FUNCTION public.get_unified_leaderboard_scoped(
    p_kingdom_id UUID,
    p_feature_key TEXT,
    p_higher_is_better BOOLEAN DEFAULT true
)
RETURNS TABLE (
    rank_position BIGINT,
    player_user_id UUID,
    authorized_value NUMERIC,
    is_value_hidden BOOLEAN,
    opted_in_count BIGINT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_opted_count BIGINT;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required';
    END IF;

    IF public.is_system_owner(auth.uid()) THEN
        RAISE EXCEPTION 'Owner is isolated from internal kingdom leaderboards';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.kingdom_memberships km
        WHERE km.kingdom_id = p_kingdom_id
          AND km.user_id = auth.uid()
          AND km.membership_status = 'active'
    ) THEN
        RAISE EXCEPTION 'Access denied for kingdom %', p_kingdom_id;
    END IF;

    SELECT COUNT(*) INTO v_opted_count
    FROM public.player_feature_values pfv
    JOIN public.leaderboard_feature_preferences pref
      ON pref.user_id = pfv.user_id
     AND pref.kingdom_id = pfv.kingdom_id
     AND pref.feature_key = p_feature_key
    WHERE pfv.kingdom_id = p_kingdom_id
      AND pfv.feature_key = p_feature_key
      AND pfv.numeric_value IS NOT NULL
      AND pref.participation_level IN ('rank_only', 'rank_and_value');

    RETURN QUERY
    WITH ranked AS (
        SELECT
            pfv.user_id,
            pfv.numeric_value,
            pref.participation_level,
            CASE
                WHEN p_higher_is_better THEN DENSE_RANK() OVER (ORDER BY pfv.numeric_value DESC)
                ELSE DENSE_RANK() OVER (ORDER BY pfv.numeric_value ASC)
            END AS rn
        FROM public.player_feature_values pfv
        JOIN public.leaderboard_feature_preferences pref
          ON pref.user_id = pfv.user_id
         AND pref.kingdom_id = pfv.kingdom_id
         AND pref.feature_key = p_feature_key
        WHERE pfv.kingdom_id = p_kingdom_id
          AND pfv.feature_key = p_feature_key
          AND pfv.numeric_value IS NOT NULL
          AND pref.participation_level IN ('rank_only', 'rank_and_value')
    )
    SELECT
        r.rn AS rank_position,
        r.user_id AS player_user_id,
        CASE
            WHEN r.participation_level = 'rank_only' THEN NULL
            ELSE r.numeric_value
        END AS authorized_value,
        (r.participation_level = 'rank_only') AS is_value_hidden,
        v_opted_count AS opted_in_count
    FROM ranked r
    ORDER BY r.rn;
END;
$$;

REVOKE ALL ON FUNCTION public.get_unified_leaderboard_scoped(UUID, TEXT, BOOLEAN) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_unified_leaderboard_scoped(UUID, TEXT, BOOLEAN) TO authenticated;

-- Revoke legacy get_kingdom_leaderboard (no active Dart callers)
REVOKE ALL ON FUNCTION public.get_kingdom_leaderboard(UUID, TEXT) FROM PUBLIC, anon, authenticated;

-- 4. Lock down record_login_attempt from anon/public (Phase 4 Edge Function contract)
REVOKE ALL ON FUNCTION public.record_login_attempt(TEXT, BOOLEAN) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_login_attempt(TEXT, BOOLEAN) TO service_role;

-- 5. Fix war_post_feedback & war_march_audit_logs (use membership_status & has_role + verified INSERT)
DROP POLICY IF EXISTS phase4_feedback_select_scoped ON public.war_post_feedback;
CREATE POLICY phase4_feedback_select_scoped ON public.war_post_feedback
    FOR SELECT TO authenticated
    USING (
        author_user_id = auth.uid()
        OR (
            NOT public.is_system_owner(auth.uid())
            AND EXISTS (
                SELECT 1 FROM public.kingdom_memberships km
                WHERE km.user_id = auth.uid()
                  AND km.kingdom_id = war_post_feedback.kingdom_id
                  AND km.membership_status = 'active'
            )
            AND (
                public.has_role('coordinator', war_post_feedback.kingdom_id, auth.uid())
                OR public.has_role('kingdom_owner', war_post_feedback.kingdom_id, auth.uid())
                OR public.has_role('assistant_coordinator', war_post_feedback.kingdom_id, auth.uid())
            )
        )
    );

DROP POLICY IF EXISTS phase4_feedback_review_update ON public.war_post_feedback;
CREATE POLICY phase4_feedback_review_update ON public.war_post_feedback
    FOR UPDATE TO authenticated
    USING (
        NOT public.is_system_owner(auth.uid())
        AND EXISTS (
            SELECT 1 FROM public.kingdom_memberships km
            WHERE km.user_id = auth.uid()
              AND km.kingdom_id = war_post_feedback.kingdom_id
              AND km.membership_status = 'active'
        )
        AND (
            public.has_role('coordinator', war_post_feedback.kingdom_id, auth.uid())
            OR public.has_role('kingdom_owner', war_post_feedback.kingdom_id, auth.uid())
            OR public.has_role('assistant_coordinator', war_post_feedback.kingdom_id, auth.uid())
        )
    );

DROP POLICY IF EXISTS phase4_march_audit_select_kingdom ON public.war_march_audit_logs;
CREATE POLICY phase4_march_audit_select_kingdom ON public.war_march_audit_logs
    FOR SELECT TO authenticated
    USING (
        NOT public.is_system_owner(auth.uid())
        AND EXISTS (
            SELECT 1 FROM public.kingdom_memberships km
            WHERE km.user_id = auth.uid()
              AND km.kingdom_id = war_march_audit_logs.kingdom_id
              AND km.membership_status = 'active'
        )
    );

DROP POLICY IF EXISTS phase4_march_audit_insert_verified ON public.war_march_audit_logs;
CREATE POLICY phase4_march_audit_insert_verified ON public.war_march_audit_logs
    FOR INSERT TO authenticated
    WITH CHECK (
        actor_user_id = auth.uid()
        AND NOT public.is_system_owner(auth.uid())
        AND kingdom_id IS NOT NULL
        AND EXISTS (
            SELECT 1 FROM public.kingdom_memberships km
            WHERE km.user_id = auth.uid()
              AND km.kingdom_id = war_march_audit_logs.kingdom_id
              AND km.membership_status = 'active'
        )
        AND (
            public.has_role('coordinator', war_march_audit_logs.kingdom_id, auth.uid())
            OR public.has_role('kingdom_owner', war_march_audit_logs.kingdom_id, auth.uid())
            OR public.has_role('assistant_coordinator', war_march_audit_logs.kingdom_id, auth.uid())
        )
    );

-- 6. Remove Owner bypass from wars_manage (Owner is isolated from internal kingdom wars)
DROP POLICY IF EXISTS "wars_manage" ON public.wars;
CREATE POLICY "wars_manage" ON public.wars
    FOR ALL TO authenticated
    USING (
        NOT public.is_system_owner(auth.uid())
        AND kingdom_id IS NOT NULL
        AND (
            public.has_role('coordinator', kingdom_id, auth.uid())
            OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
        )
    )
    WITH CHECK (
        NOT public.is_system_owner(auth.uid())
        AND kingdom_id IS NOT NULL
        AND (
            public.has_role('coordinator', kingdom_id, auth.uid())
            OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
        )
    );

-- 7. Phase 3B Contracts: Combat Buffs, Tactical Orders, Atomic Settlement, Weapons, Cards, Power Sources
CREATE TABLE IF NOT EXISTS public.combat_buff_definitions (
    buff_key TEXT PRIMARY KEY,
    display_name TEXT NOT NULL,
    target_stat TEXT NOT NULL,
    bonus_percent NUMERIC,
    duration_seconds INTEGER NOT NULL DEFAULT 0,
    conditions TEXT,
    stacking_group TEXT,
    allowed_war_types TEXT[] NOT NULL DEFAULT '{}',
    status TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'preview', 'published', 'archived')),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);

CREATE TABLE IF NOT EXISTS public.player_combat_buffs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    buff_key TEXT NOT NULL REFERENCES public.combat_buff_definitions(buff_key) ON DELETE RESTRICT,
    started_at_utc TIMESTAMPTZ NOT NULL,
    ends_at_utc TIMESTAMPTZ NOT NULL,
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'expired', 'cancelled')),
    source TEXT NOT NULL DEFAULT 'player_ui',
    UNIQUE (user_id, kingdom_id, buff_key, started_at_utc)
);

CREATE TABLE IF NOT EXISTS public.war_tactical_orders (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    war_id TEXT NOT NULL REFERENCES public.wars(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    order_type TEXT NOT NULL,
    description TEXT,
    execute_at_utc TIMESTAMPTZ,
    sort_order INTEGER NOT NULL DEFAULT 0,
    target_scope TEXT NOT NULL DEFAULT 'all',
    target_ids TEXT[] NOT NULL DEFAULT '{}',
    troop_type TEXT,
    troop_count INTEGER,
    required_reserve INTEGER,
    consumption_limit NUMERIC,
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'in_progress', 'completed', 'cancelled')),
    created_by UUID NOT NULL REFERENCES auth.users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);

CREATE TABLE IF NOT EXISTS public.war_order_attempts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES public.war_tactical_orders(id) ON DELETE CASCADE,
    player_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    outcome TEXT NOT NULL CHECK (outcome IN ('success', 'failed')),
    confirmed_consumption NUMERIC,
    notes TEXT,
    recorded_at_utc TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);

CREATE TABLE IF NOT EXISTS public.war_atomic_settlements (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    war_id TEXT NOT NULL REFERENCES public.wars(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    player_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    idempotency_key TEXT NOT NULL UNIQUE,
    status TEXT NOT NULL DEFAULT 'pending_player_confirmation'
        CHECK (status IN ('pending_player_confirmation', 'settled', 'conflict_detected', 'skipped')),
    previous_troops_json JSONB NOT NULL,
    settled_troops_json JSONB,
    expected_profile_revision INTEGER NOT NULL,
    settled_at_utc TIMESTAMPTZ,
    UNIQUE (war_id, player_user_id)
);

CREATE TABLE IF NOT EXISTS public.unified_reference_catalog (
    item_id TEXT PRIMARY KEY,
    domain_type TEXT NOT NULL CHECK (domain_type IN ('weapon', 'super_skill_card', 'power_source')),
    name_arabic TEXT NOT NULL,
    rank_label TEXT,
    category_label TEXT,
    metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'preview', 'published', 'archived')),
    version_number INTEGER NOT NULL DEFAULT 1,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);

CREATE TABLE IF NOT EXISTS public.player_reference_ownership (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    item_id TEXT NOT NULL REFERENCES public.unified_reference_catalog(item_id) ON DELETE RESTRICT,
    is_owned BOOLEAN, -- NULL = Unknown (Null != False)
    current_level INTEGER,
    current_stars INTEGER,
    shards_count INTEGER,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
    UNIQUE (user_id, kingdom_id, item_id)
);

ALTER TABLE public.combat_buff_definitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_combat_buffs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.war_tactical_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.war_order_attempts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.war_atomic_settlements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.unified_reference_catalog ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_reference_ownership ENABLE ROW LEVEL SECURITY;

CREATE POLICY ref_cat_read_published ON public.unified_reference_catalog
    FOR SELECT TO authenticated
    USING (status = 'published' OR public.is_system_owner(auth.uid()));

CREATE POLICY ref_cat_owner_write ON public.unified_reference_catalog
    FOR ALL TO authenticated
    USING (public.is_system_owner(auth.uid()))
    WITH CHECK (public.is_system_owner(auth.uid()));

CREATE POLICY player_ref_own_all ON public.player_reference_ownership
    FOR ALL TO authenticated
    USING (user_id = auth.uid() AND NOT public.is_system_owner(auth.uid()))
    WITH CHECK (user_id = auth.uid() AND NOT public.is_system_owner(auth.uid()));
