-- ============================================================================
-- Phase 3A Forward-Only RLS Fixes & Kingdom Contracts (NO LIVE EXECUTION)
-- Fixes gaps identified in 20261226000001 and adds Phase 3A backend contracts
-- ============================================================================

-- 1. Enable RLS on definition & expert tables (missed in 20261226000001)
ALTER TABLE public.inventory_item_definitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inventory_tier_definitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.box_conversion_options ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.evolution_experts ENABLE ROW LEVEL SECURITY;

CREATE POLICY inv_defs_select_auth ON public.inventory_item_definitions
    FOR SELECT TO authenticated USING (is_enabled = true OR public.has_role('owner', NULL, auth.uid()));
CREATE POLICY inv_defs_owner_all ON public.inventory_item_definitions
    FOR ALL TO authenticated USING (public.has_role('owner', NULL, auth.uid()))
    WITH CHECK (public.has_role('owner', NULL, auth.uid()));

CREATE POLICY inv_tiers_select_auth ON public.inventory_tier_definitions
    FOR SELECT TO authenticated USING (is_enabled = true OR public.has_role('owner', NULL, auth.uid()));
CREATE POLICY inv_tiers_owner_all ON public.inventory_tier_definitions
    FOR ALL TO authenticated USING (public.has_role('owner', NULL, auth.uid()))
    WITH CHECK (public.has_role('owner', NULL, auth.uid()));

CREATE POLICY box_opts_select_auth ON public.box_conversion_options
    FOR SELECT TO authenticated USING (true);
CREATE POLICY box_opts_owner_all ON public.box_conversion_options
    FOR ALL TO authenticated USING (public.has_role('owner', NULL, auth.uid()))
    WITH CHECK (public.has_role('owner', NULL, auth.uid()));

CREATE POLICY evo_experts_select_auth ON public.evolution_experts
    FOR SELECT TO authenticated USING (is_active = true OR public.has_role('owner', NULL, auth.uid()));
CREATE POLICY evo_experts_owner_all ON public.evolution_experts
    FOR ALL TO authenticated USING (public.has_role('owner', NULL, auth.uid()))
    WITH CHECK (public.has_role('owner', NULL, auth.uid()));

-- 2. Strict RLS on player_inventory_entries & player_hero_ownership (Owner isolated)
CREATE POLICY player_inv_own_all ON public.player_inventory_entries
    FOR ALL TO authenticated
    USING (user_id = auth.uid() AND NOT public.has_role('owner', NULL, auth.uid()))
    WITH CHECK (user_id = auth.uid() AND NOT public.has_role('owner', NULL, auth.uid()));

CREATE POLICY player_inv_coord_granted_read ON public.player_inventory_entries
    FOR SELECT TO authenticated
    USING (
        (public.has_role('coordinator', kingdom_id, auth.uid())
         OR public.has_role('kingdom_owner', kingdom_id, auth.uid()))
        AND EXISTS (
            SELECT 1 FROM public.data_share_grants g
            WHERE g.owner_user_id = player_inventory_entries.user_id
              AND g.kingdom_id = player_inventory_entries.kingdom_id
              AND g.feature_key = 'player_inventory'
              AND g.can_view = true
              AND (g.expires_at IS NULL OR g.expires_at > timezone('utc', now()))
        )
    );

CREATE POLICY player_hero_own_all ON public.player_hero_ownership
    FOR ALL TO authenticated
    USING (user_id = auth.uid() AND NOT public.has_role('owner', NULL, auth.uid()))
    WITH CHECK (user_id = auth.uid() AND NOT public.has_role('owner', NULL, auth.uid()));

-- 3. Harden player_data_audit_log (replace overly permissive insert policy)
DROP POLICY IF EXISTS player_audit_insert_self ON public.player_data_audit_log;
CREATE POLICY player_audit_insert_verified ON public.player_data_audit_log
    FOR INSERT TO authenticated
    WITH CHECK (
        actor_user_id = auth.uid()
        AND (
            target_user_id = auth.uid()
            OR public.has_role('coordinator', kingdom_id, auth.uid())
        )
    );
REVOKE UPDATE, DELETE ON public.player_data_audit_log FROM authenticated;

-- 4. Phase 3A Contracts: Leaderboard Preferences, Persistent Groups, Table Templates
CREATE TABLE IF NOT EXISTS public.leaderboard_feature_preferences (
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    feature_key TEXT NOT NULL,
    participation_level TEXT NOT NULL DEFAULT 'none'
        CHECK (participation_level IN ('none', 'rank_only', 'rank_and_value')),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
    PRIMARY KEY (user_id, kingdom_id, feature_key)
);

ALTER TABLE public.leaderboard_feature_preferences ENABLE ROW LEVEL SECURITY;

CREATE POLICY lb_prefs_own_all ON public.leaderboard_feature_preferences
    FOR ALL TO authenticated
    USING (user_id = auth.uid())
    WITH CHECK (user_id = auth.uid());

CREATE TABLE IF NOT EXISTS public.kingdom_persistent_groups (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    created_by UUID NOT NULL REFERENCES auth.users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);

CREATE TABLE IF NOT EXISTS public.kingdom_group_members (
    group_id UUID NOT NULL REFERENCES public.kingdom_persistent_groups(id) ON DELETE CASCADE,
    player_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    added_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
    PRIMARY KEY (group_id, player_user_id)
);

CREATE TABLE IF NOT EXISTS public.kingdom_table_templates (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    name_arabic TEXT NOT NULL,
    selected_field_keys TEXT[] NOT NULL DEFAULT '{}',
    group_id UUID REFERENCES public.kingdom_persistent_groups(id) ON DELETE SET NULL,
    created_by UUID NOT NULL REFERENCES auth.users(id),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);

ALTER TABLE public.kingdom_persistent_groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.kingdom_group_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.kingdom_table_templates ENABLE ROW LEVEL SECURITY;

CREATE POLICY kd_groups_coord_all ON public.kingdom_persistent_groups
    FOR ALL TO authenticated
    USING (
        public.has_role('coordinator', kingdom_id, auth.uid())
        OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
    )
    WITH CHECK (
        public.has_role('coordinator', kingdom_id, auth.uid())
        OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
    );

CREATE POLICY kd_group_members_coord_all ON public.kingdom_group_members
    FOR ALL TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.kingdom_persistent_groups g
            WHERE g.id = kingdom_group_members.group_id
              AND (public.has_role('coordinator', g.kingdom_id, auth.uid())
                   OR public.has_role('kingdom_owner', g.kingdom_id, auth.uid()))
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.kingdom_persistent_groups g
            WHERE g.id = kingdom_group_members.group_id
              AND (public.has_role('coordinator', g.kingdom_id, auth.uid())
                   OR public.has_role('kingdom_owner', g.kingdom_id, auth.uid()))
        )
    );

CREATE POLICY kd_templates_coord_all ON public.kingdom_table_templates
    FOR ALL TO authenticated
    USING (
        public.has_role('coordinator', kingdom_id, auth.uid())
        OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
    )
    WITH CHECK (
        public.has_role('coordinator', kingdom_id, auth.uid())
        OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
    );

-- 5. Secure Leaderboard RPC (never returns hidden values when participation_level = 'rank_only')
CREATE OR REPLACE FUNCTION public.get_unified_leaderboard_scoped(
    p_kingdom_id UUID,
    p_feature_key TEXT,
    p_higher_is_better BOOLEAN DEFAULT true
)
RETURNS TABLE (
    rank_position BIGINT,
    player_user_id UUID,
    authorized_value NUMERIC,
    is_value_hidden BOOLEAN
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.kingdom_memberships km
        WHERE km.kingdom_id = p_kingdom_id AND km.user_id = auth.uid()
    ) THEN
        RAISE EXCEPTION 'Access denied for kingdom %', p_kingdom_id;
    END IF;

    RETURN QUERY
    WITH ranked AS (
        SELECT
            pfv.user_id,
            pfv.numeric_value,
            pref.participation_level,
            CASE
                WHEN p_higher_is_better THEN ROW_NUMBER() OVER (ORDER BY pfv.numeric_value DESC)
                ELSE ROW_NUMBER() OVER (ORDER BY pfv.numeric_value ASC)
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
        (r.participation_level = 'rank_only') AS is_value_hidden
    FROM ranked r
    ORDER BY r.rn;
END;
$$;

REVOKE ALL ON FUNCTION public.get_unified_leaderboard_scoped(UUID, TEXT, BOOLEAN) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_unified_leaderboard_scoped(UUID, TEXT, BOOLEAN) TO authenticated;
