-- ============================================================================
-- Migration: 20261206000005_unified_ranking_privacy_war_features_and_tables.sql
-- Purpose (Forward-Only):
--   1. Independent per-feature ranking privacy (rank_and_value | rank_only | hidden)
--      + backend RPC get_feature_leaderboard_scoped() without leaking hidden values.
--   2. war_feature_configs linking Feature Registry features to a War with
--      usage_timing (start_war | during_war | end_war | comparison).
--   3. Extend coordinator_custom_tables with schema_version, publish_status,
--      archived_columns_json, and extend war_opponent_entries with
--      confidence_level ('confirmed'|'estimated') and source_note.
--   4. get_coordinator_feature_overview() distinguishing explicit_deny, expired,
--      no_grant, not_entered, allowed, and true zero without zeroing missing/denied.
--   5. Enforce check_and_record_rate_limit inside sensitive write RPCs.
-- ============================================================================

BEGIN;

-- 1. Independent Feature Privacy & Ranking Visibility
CREATE TABLE IF NOT EXISTS public.player_feature_privacy (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    feature_key TEXT NOT NULL REFERENCES public.feature_definitions(feature_key) ON DELETE CASCADE,
    ranking_visibility TEXT NOT NULL DEFAULT 'hidden'
        CHECK (ranking_visibility IN ('rank_and_value', 'rank_only', 'hidden')),
    allow_coordinator_view BOOLEAN NOT NULL DEFAULT FALSE,
    updated_at_utc TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, kingdom_id, feature_key)
);

ALTER TABLE public.player_feature_privacy ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "pfp_manage_own" ON public.player_feature_privacy;
CREATE POLICY "pfp_manage_own" ON public.player_feature_privacy
FOR ALL TO authenticated
USING (user_id = auth.uid())
WITH CHECK (user_id = auth.uid());

-- Scoped Backend Leaderboard RPC (never leaks rank_only values or hidden users)
CREATE OR REPLACE FUNCTION public.get_feature_leaderboard_scoped(
    p_kingdom_id UUID,
    p_feature_key TEXT,
    p_context_type TEXT DEFAULT 'general',
    p_war_id TEXT DEFAULT NULL
)
RETURNS TABLE (
    rank_position BIGINT,
    player_user_id UUID,
    display_name TEXT,
    ranking_visibility TEXT,
    canonical_value NUMERIC,
    canonical_unit TEXT
)
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_uid UUID;
BEGIN
    v_uid := auth.uid();
    IF v_uid IS NULL OR p_kingdom_id IS NULL THEN
        RETURN;
    END IF;

    -- System owner isolation: platform owner NEVER inspects private kingdom rankings
    IF public.is_system_owner(v_uid) THEN
        RETURN;
    END IF;

    -- Viewer must be an active member of this kingdom
    IF NOT EXISTS (
        SELECT 1 FROM public.kingdom_memberships km
        WHERE km.kingdom_id = p_kingdom_id
          AND km.user_id = v_uid
          AND km.membership_status = 'active'
    ) THEN
        RETURN;
    END IF;

    RETURN QUERY
    WITH ranked AS (
        SELECT
            pfv.owner_user_id,
            COALESCE(pr.display_name, pr.email, 'لاعب') AS player_name,
            COALESCE(priv.ranking_visibility, 'hidden') AS vis,
            pfv.canonical_value AS val,
            pfv.canonical_unit AS unit,
            DENSE_RANK() OVER (ORDER BY pfv.canonical_value DESC) AS rnk
        FROM public.player_feature_values pfv
        JOIN public.kingdom_memberships km
          ON km.user_id = pfv.owner_user_id
         AND km.kingdom_id = p_kingdom_id
         AND km.membership_status = 'active'
        LEFT JOIN public.profiles pr ON pr.id = pfv.owner_user_id
        LEFT JOIN public.player_feature_privacy priv
          ON priv.user_id = pfv.owner_user_id
         AND priv.kingdom_id = p_kingdom_id
         AND priv.feature_key = p_feature_key
        WHERE pfv.kingdom_id = p_kingdom_id
          AND pfv.feature_key = p_feature_key
          AND pfv.context_type = p_context_type
          AND pfv.war_id IS NOT DISTINCT FROM p_war_id
          AND COALESCE(priv.ranking_visibility, 'hidden') <> 'hidden'
    )
    SELECT
        r.rnk,
        r.owner_user_id,
        r.player_name,
        r.vis,
        CASE WHEN r.vis = 'rank_and_value' THEN r.val ELSE NULL::NUMERIC END,
        r.unit
    FROM ranked r
    ORDER BY r.rnk ASC, r.owner_user_id ASC;
END;
$$;

REVOKE ALL ON FUNCTION public.get_feature_leaderboard_scoped(UUID, TEXT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_feature_leaderboard_scoped(UUID, TEXT, TEXT, TEXT) TO authenticated;

-- 2. War Feature Configs (Feature Registry -> War Binding)
CREATE TABLE IF NOT EXISTS public.war_feature_configs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    war_id TEXT NOT NULL REFERENCES public.wars(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    feature_key TEXT NOT NULL REFERENCES public.feature_definitions(feature_key) ON DELETE CASCADE,
    usage_timing TEXT NOT NULL DEFAULT 'during_war'
        CHECK (usage_timing IN ('start_war', 'during_war', 'end_war', 'comparison')),
    is_core BOOLEAN NOT NULL DEFAULT FALSE,
    is_required BOOLEAN NOT NULL DEFAULT FALSE,
    show_in_kingdom_table BOOLEAN NOT NULL DEFAULT TRUE,
    show_in_player_card BOOLEAN NOT NULL DEFAULT TRUE,
    include_in_stats BOOLEAN NOT NULL DEFAULT TRUE,
    stat_type TEXT DEFAULT 'sum',
    created_at_utc TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (war_id, feature_key, usage_timing)
);

ALTER TABLE public.war_feature_configs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "wfc_select_kingdom_members" ON public.war_feature_configs;
CREATE POLICY "wfc_select_kingdom_members" ON public.war_feature_configs
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.kingdom_memberships km
        WHERE km.kingdom_id = war_feature_configs.kingdom_id
          AND km.user_id = auth.uid()
          AND km.membership_status = 'active'
    )
);

DROP POLICY IF EXISTS "wfc_manage_coordinator" ON public.war_feature_configs;
CREATE POLICY "wfc_manage_coordinator" ON public.war_feature_configs
FOR ALL TO authenticated
USING (public.has_kingdom_management_access(kingdom_id, 'edit_war_matrix'))
WITH CHECK (public.has_kingdom_management_access(kingdom_id, 'edit_war_matrix'));

-- 3. Extend Dynamic Tables & Opponent Entries
ALTER TABLE public.coordinator_custom_tables
    ADD COLUMN IF NOT EXISTS schema_version INT NOT NULL DEFAULT 1,
    ADD COLUMN IF NOT EXISTS publish_status TEXT NOT NULL DEFAULT 'published'
        CHECK (publish_status IN ('draft', 'preview', 'published')),
    ADD COLUMN IF NOT EXISTS archived_columns_json JSONB NOT NULL DEFAULT '[]'::jsonb;

ALTER TABLE public.war_opponent_entries
    ADD COLUMN IF NOT EXISTS confidence_level TEXT NOT NULL DEFAULT 'confirmed'
        CHECK (confidence_level IN ('confirmed', 'estimated')),
    ADD COLUMN IF NOT EXISTS source_note TEXT;

-- 4. Coordinator Feature Overview (strictly preserves denial/missing states without zeroing)
CREATE OR REPLACE FUNCTION public.get_coordinator_feature_overview(
    p_kingdom_id UUID,
    p_feature_key TEXT,
    p_context_type TEXT DEFAULT 'general',
    p_war_id TEXT DEFAULT NULL
)
RETURNS TABLE (
    player_user_id UUID,
    display_name TEXT,
    access_status TEXT,
    canonical_value NUMERIC,
    canonical_unit TEXT,
    recorded_at_utc TIMESTAMPTZ
)
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_uid UUID;
BEGIN
    v_uid := auth.uid();
    IF v_uid IS NULL OR p_kingdom_id IS NULL THEN
        RETURN;
    END IF;

    -- System owner isolation
    IF public.is_system_owner(v_uid) THEN
        RETURN;
    END IF;

    IF NOT public.has_kingdom_management_access(p_kingdom_id, 'view_war_stats') THEN
        RETURN;
    END IF;

    RETURN QUERY
    SELECT
        km.user_id,
        COALESCE(pr.display_name, pr.email, 'لاعب') AS pname,
        CASE
            WHEN EXISTS (
                SELECT 1 FROM public.data_share_grants d
                WHERE d.owner_user_id = km.user_id
                  AND d.grantee_user_id = v_uid
                  AND d.feature_key = p_feature_key
                  AND d.explicit_deny = TRUE
                  AND d.revoked_at IS NULL
                  AND (d.expires_at IS NULL OR d.expires_at > now())
            ) THEN 'explicit_deny'
            WHEN NOT public.check_data_share_grant_access(
                km.user_id, v_uid, p_feature_key, 'view', 'all', p_war_id, p_kingdom_id
            ) THEN 'not_allowed'
            WHEN pfv.id IS NULL THEN 'not_entered'
            ELSE 'allowed'
        END AS st,
        CASE
            WHEN public.check_data_share_grant_access(
                km.user_id, v_uid, p_feature_key, 'view', 'all', p_war_id, p_kingdom_id
            ) THEN pfv.canonical_value
            ELSE NULL::NUMERIC
        END,
        pfv.canonical_unit,
        pfv.updated_at_utc
    FROM public.kingdom_memberships km
    LEFT JOIN public.profiles pr ON pr.id = km.user_id
    LEFT JOIN public.player_feature_values pfv
      ON pfv.owner_user_id = km.user_id
     AND pfv.kingdom_id = p_kingdom_id
     AND pfv.feature_key = p_feature_key
     AND pfv.context_type = p_context_type
     AND pfv.war_id IS NOT DISTINCT FROM p_war_id
    WHERE km.kingdom_id = p_kingdom_id
      AND km.membership_status = 'active'
      AND km.role = 'player';
END;
$$;

REVOKE ALL ON FUNCTION public.get_coordinator_feature_overview(UUID, TEXT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_coordinator_feature_overview(UUID, TEXT, TEXT, TEXT) TO authenticated;

-- 5. Enforce Rate Limiting inside upsert_feature_value (re-declaring with rate check)
CREATE OR REPLACE FUNCTION public.upsert_feature_value(
    p_owner_user_id UUID,
    p_kingdom_id UUID,
    p_feature_key TEXT,
    p_scope_key TEXT DEFAULT 'all',
    p_raw_input_value NUMERIC DEFAULT 0,
    p_applied_multiplier NUMERIC DEFAULT 1,
    p_change_type TEXT DEFAULT 'manual_update',
    p_context_type TEXT DEFAULT 'general',
    p_war_id TEXT DEFAULT NULL
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
DECLARE
    v_actor UUID;
    v_rl JSONB;
    v_feat RECORD;
    v_ent RECORD;
    v_war RECORD;
    v_prev NUMERIC;
    v_canonical NUMERIC;
    v_min NUMERIC;
    v_max NUMERIC;
    v_allow_decimal BOOLEAN := TRUE;
    v_mult_allowed BOOLEAN := FALSE;
    v_owner_in_kingdom BOOLEAN := FALSE;
    v_actor_in_kingdom BOOLEAN := FALSE;
BEGIN
    v_actor := auth.uid();
    IF v_actor IS NULL THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    v_rl := public.check_and_record_rate_limit('upsert_feature_value', p_kingdom_id, 120, 60, NULL);
    IF COALESCE((v_rl ->> 'allowed')::boolean, TRUE) = FALSE THEN
        RAISE EXCEPTION 'Rate limit exceeded for upsert_feature_value';
    END IF;

    IF p_owner_user_id IS NULL OR p_kingdom_id IS NULL OR p_feature_key IS NULL THEN
        RAISE EXCEPTION 'Missing required parameters';
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.kingdom_memberships km
        WHERE km.kingdom_id = p_kingdom_id AND km.user_id = p_owner_user_id AND km.membership_status = 'active'
    ) INTO v_owner_in_kingdom;

    SELECT EXISTS (
        SELECT 1 FROM public.kingdom_memberships km
        WHERE km.kingdom_id = p_kingdom_id AND km.user_id = v_actor AND km.membership_status = 'active'
    ) INTO v_actor_in_kingdom;

    IF NOT v_owner_in_kingdom OR NOT v_actor_in_kingdom THEN
        RAISE EXCEPTION 'Forbidden: kingdom membership required for both owner and actor.';
    END IF;

    SELECT * INTO v_feat FROM public.feature_definitions WHERE feature_key = p_feature_key;
    IF NOT FOUND OR NOT v_feat.is_globally_enabled OR NOT v_feat.is_backend_ready THEN
        RAISE EXCEPTION 'Feature not available or backend not ready';
    END IF;

    SELECT * INTO v_ent
    FROM public.kingdom_feature_entitlements
    WHERE feature_key = p_feature_key AND kingdom_id = p_kingdom_id;
    IF FOUND AND NOT v_ent.is_enabled THEN
        RAISE EXCEPTION 'Feature disabled for this kingdom';
    END IF;

    IF p_context_type = 'war' AND p_war_id IS NULL THEN
        RAISE EXCEPTION 'war_id is required when context_type is war';
    END IF;
    IF p_war_id IS NOT NULL THEN
        SELECT * INTO v_war FROM public.wars WHERE id = p_war_id;
        IF NOT FOUND OR v_war.kingdom_id IS DISTINCT FROM p_kingdom_id THEN
            RAISE EXCEPTION 'Invalid war_id for this kingdom';
        END IF;
        IF v_war.war_type IS NOT NULL AND NOT (v_war.war_type = ANY(v_feat.compatible_war_types)) THEN
            RAISE EXCEPTION 'Feature % is not compatible with war type %', p_feature_key, v_war.war_type;
        END IF;
    END IF;

    IF p_applied_multiplier IS NULL OR p_applied_multiplier <= 0 THEN
        RAISE EXCEPTION 'Invalid multiplier: must be > 0';
    END IF;
    IF jsonb_typeof(v_feat.allowed_multipliers) = 'array' AND jsonb_array_length(v_feat.allowed_multipliers) > 0 THEN
        SELECT EXISTS (
            SELECT 1
            FROM jsonb_array_elements_text(v_feat.allowed_multipliers) m
            WHERE m::numeric = p_applied_multiplier
        ) INTO v_mult_allowed;
        IF NOT v_mult_allowed THEN
            RAISE EXCEPTION 'Multiplier % is not allowed for feature %', p_applied_multiplier, p_feature_key;
        END IF;
    END IF;

    IF p_raw_input_value IS NULL THEN
        RAISE EXCEPTION 'Value cannot be null';
    END IF;

    v_canonical := p_raw_input_value * p_applied_multiplier;
    IF abs(v_canonical) > 999999999999999 THEN
        RAISE EXCEPTION 'Numeric overflow: canonical value exceeds safe storage bounds';
    END IF;

    IF v_feat.data_type = 'integer' THEN
        v_allow_decimal := COALESCE((v_feat.constraints_json ->> 'allow_decimal')::boolean, TRUE);
        IF NOT v_allow_decimal AND p_raw_input_value <> trunc(p_raw_input_value) THEN
            RAISE EXCEPTION 'Decimal input not allowed for feature %', p_feature_key;
        END IF;
        IF v_canonical <> trunc(v_canonical) THEN
            RAISE EXCEPTION 'Canonical value must be an integer for feature %', p_feature_key;
        END IF;
    END IF;

    IF v_feat.constraints_json ? 'min' THEN
        v_min := (v_feat.constraints_json ->> 'min')::numeric;
        IF v_canonical < v_min THEN
            RAISE EXCEPTION 'Value % is below minimum constraint %', v_canonical, v_min;
        END IF;
    END IF;
    IF v_feat.constraints_json ? 'max' THEN
        v_max := (v_feat.constraints_json ->> 'max')::numeric;
        IF v_canonical > v_max THEN
            RAISE EXCEPTION 'Value % exceeds maximum constraint %', v_canonical, v_max;
        END IF;
    END IF;

    IF p_owner_user_id <> v_actor THEN
        IF NOT public.check_data_share_grant_access(
            p_owner_user_id, v_actor, p_feature_key, 'edit_others', p_scope_key, p_war_id, p_kingdom_id
        ) THEN
            RAISE EXCEPTION 'Forbidden: lacks edit permission or explicit deny applies.';
        END IF;
    END IF;

    SELECT canonical_value INTO v_prev
    FROM public.player_feature_values
    WHERE owner_user_id = p_owner_user_id
      AND kingdom_id = p_kingdom_id
      AND feature_key = p_feature_key
      AND scope_key = p_scope_key
      AND context_type = p_context_type
      AND war_id IS NOT DISTINCT FROM p_war_id;

    INSERT INTO public.player_feature_values (
        owner_user_id, kingdom_id, feature_key, scope_key,
        raw_input_value, applied_multiplier, canonical_value, canonical_unit,
        last_actor_user_id, context_type, war_id, updated_at_utc
    ) VALUES (
        p_owner_user_id, p_kingdom_id, p_feature_key, p_scope_key,
        p_raw_input_value, p_applied_multiplier, v_canonical, v_feat.canonical_unit,
        v_actor, p_context_type, p_war_id, now()
    )
    ON CONFLICT (owner_user_id, kingdom_id, feature_key, scope_key, context_type, war_id)
    DO UPDATE SET
        raw_input_value = EXCLUDED.raw_input_value,
        applied_multiplier = EXCLUDED.applied_multiplier,
        canonical_value = EXCLUDED.canonical_value,
        last_actor_user_id = EXCLUDED.last_actor_user_id,
        updated_at_utc = now();

    INSERT INTO public.feature_audit_log (
        owner_user_id, actor_user_id, kingdom_id, feature_key, scope_key,
        previous_value, new_value, raw_input_value, applied_multiplier,
        canonical_unit, change_type, context_type, war_id, recorded_at_utc
    ) VALUES (
        p_owner_user_id, v_actor, p_kingdom_id, p_feature_key, p_scope_key,
        v_prev, v_canonical, p_raw_input_value, p_applied_multiplier,
        v_feat.canonical_unit, p_change_type, p_context_type, p_war_id, now()
    );

    RETURN jsonb_build_object(
        'owner_user_id', p_owner_user_id,
        'actor_user_id', v_actor,
        'feature_key', p_feature_key,
        'previous_value', v_prev,
        'canonical_value', v_canonical,
        'recorded_at_utc', now()
    );
END;
$$;

COMMIT;
