-- ============================================================================
-- Migration: 20261206000001_security_explicit_deny_column_perms_and_validation.sql
-- Purpose (Forward-Only Security & Backend Validation Hardening):
--   1. Centralize data_share_grants evaluation in check_data_share_grant_access()
--      with strict NOT EXISTS Explicit Deny override, kingdom isolation,
--      expiration, revocation, scope matching, and Deny-by-Default.
--   2. Update pfv_select_scoped, fal_select_scoped, fet_select_scoped,
--      has_data_share_access, has_hierarchical_feature_access, and
--      upsert_feature_value to use check_data_share_grant_access().
--   3. Enforce full server-side validation in upsert_feature_value()
--      (is_backend_ready, kingdom entitlements, membership isolation,
--      war_type compatibility, allowed_multipliers, data_type, min/max, overflow).
--   4. Implement per-column opponent permissions from
--      coordinator_custom_tables.column_permissions_json in
--      check_opponent_column_permission(), submit_opponent_cell_entry(),
--      review_opponent_cell_entry(), and war_opponent_entries RLS policies.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. Central Explicit-Deny-First Grant Evaluator
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.check_data_share_grant_access(
    p_owner_id UUID,
    p_grantee_id UUID,
    p_feature_key TEXT,
    p_required_op TEXT DEFAULT 'view',
    p_scope_key TEXT DEFAULT 'all',
    p_war_id TEXT DEFAULT NULL,
    p_kingdom_id UUID DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_scope TEXT := COALESCE(NULLIF(p_scope_key, ''), 'all');
    v_op TEXT := COALESCE(NULLIF(p_required_op, ''), 'view');
    v_same_kingdom BOOLEAN := FALSE;
    v_has_allow BOOLEAN := FALSE;
    v_has_deny BOOLEAN := FALSE;
BEGIN
    IF p_owner_id IS NULL OR p_grantee_id IS NULL OR p_feature_key IS NULL THEN
        RETURN FALSE;
    END IF;

    -- Owner always owns their own data
    IF p_owner_id = p_grantee_id THEN
        RETURN TRUE;
    END IF;

    -- System owner isolation: platform owner NEVER accesses another player's private data
    IF public.is_system_owner(p_grantee_id) THEN
        RETURN FALSE;
    END IF;

    -- Kingdom isolation check
    IF p_kingdom_id IS NOT NULL THEN
        SELECT EXISTS (
            SELECT 1 FROM public.kingdom_memberships km1
            WHERE km1.kingdom_id = p_kingdom_id
              AND km1.user_id = p_owner_id
              AND km1.membership_status = 'active'
        ) AND EXISTS (
            SELECT 1 FROM public.kingdom_memberships km2
            WHERE km2.kingdom_id = p_kingdom_id
              AND km2.user_id = p_grantee_id
              AND km2.membership_status = 'active'
        ) INTO v_same_kingdom;

        IF NOT v_same_kingdom THEN
            RETURN FALSE;
        END IF;
    ELSE
        -- Even when kingdom_id is omitted, if both users have memberships, they must share an active kingdom
        IF EXISTS (SELECT 1 FROM public.kingdom_memberships km WHERE km.user_id = p_grantee_id AND km.membership_status = 'active') THEN
            SELECT EXISTS (
                SELECT 1
                FROM public.kingdom_memberships km1
                JOIN public.kingdom_memberships km2 ON km1.kingdom_id = km2.kingdom_id
                WHERE km1.user_id = p_owner_id
                  AND km2.user_id = p_grantee_id
                  AND km1.membership_status = 'active'
                  AND km2.membership_status = 'active'
            ) INTO v_same_kingdom;

            IF NOT v_same_kingdom THEN
                RETURN FALSE;
            END IF;
        END IF;
    END IF;

    -- Explicit Deny ALWAYS overrides any matching allow (general or specific)
    SELECT EXISTS (
        SELECT 1
        FROM public.data_share_grants d
        WHERE d.owner_user_id = p_owner_id
          AND d.grantee_user_id = p_grantee_id
          AND d.feature_key = p_feature_key
          AND d.explicit_deny = TRUE
          AND d.revoked_at IS NULL
          AND (d.expires_at IS NULL OR d.expires_at > now())
          AND (d.scope_key = 'all' OR d.scope_key = v_scope)
          AND (d.war_id IS NULL OR p_war_id IS NULL OR d.war_id = p_war_id)
    ) INTO v_has_deny;

    IF v_has_deny THEN
        RETURN FALSE;
    END IF;

    -- Check matching active allow grant
    SELECT EXISTS (
        SELECT 1
        FROM public.data_share_grants g
        WHERE g.owner_user_id = p_owner_id
          AND g.grantee_user_id = p_grantee_id
          AND g.feature_key = p_feature_key
          AND g.explicit_deny = FALSE
          AND g.revoked_at IS NULL
          AND (g.expires_at IS NULL OR g.expires_at > now())
          AND (g.scope_key = 'all' OR g.scope_key = v_scope)
          AND (g.war_id IS NULL OR g.war_id = p_war_id)
          AND (
              (v_op IN ('view', 'view_details') AND (g.can_view = TRUE OR g.access_level IN ('view', 'edit')))
              OR (v_op IN ('insert', 'can_insert') AND (g.can_insert = TRUE OR g.access_level = 'edit'))
              OR (v_op IN ('edit_own', 'can_edit_own') AND (g.can_edit_own = TRUE OR g.access_level = 'edit'))
              OR (v_op IN ('edit', 'edit_others', 'can_edit_others') AND (g.can_edit_others = TRUE OR g.access_level = 'edit'))
              OR (v_op IN ('review', 'can_review_approve') AND g.can_review_approve = TRUE)
              OR (v_op IN ('manage', 'can_manage_permissions') AND g.can_manage_permissions = TRUE)
          )
    ) INTO v_has_allow;

    RETURN v_has_allow;
END;
$$;

REVOKE ALL ON FUNCTION public.check_data_share_grant_access(UUID, UUID, TEXT, TEXT, TEXT, TEXT, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.check_data_share_grant_access(UUID, UUID, TEXT, TEXT, TEXT, TEXT, UUID) TO authenticated;

-- Update legacy has_data_share_access to delegate to check_data_share_grant_access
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
    SELECT public.check_data_share_grant_access(
        p_owner_id,
        auth.uid(),
        p_feature_key,
        p_required_level,
        'all',
        p_war_id,
        NULL
    );
$$;

REVOKE ALL ON FUNCTION public.has_data_share_access(UUID, TEXT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.has_data_share_access(UUID, TEXT, TEXT, TEXT) TO authenticated;

-- ----------------------------------------------------------------------------
-- 2. Harden RLS Policies on player_feature_values, feature_audit_log, feature_event_timers
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS "pfv_select_scoped" ON public.player_feature_values;
CREATE POLICY "pfv_select_scoped" ON public.player_feature_values
FOR SELECT TO authenticated
USING (
    owner_user_id = auth.uid()
    OR public.check_data_share_grant_access(
        owner_user_id,
        auth.uid(),
        feature_key,
        'view',
        scope_key,
        war_id,
        kingdom_id
    )
);

DROP POLICY IF EXISTS "fal_select_scoped" ON public.feature_audit_log;
CREATE POLICY "fal_select_scoped" ON public.feature_audit_log
FOR SELECT TO authenticated
USING (
    owner_user_id = auth.uid()
    OR public.check_data_share_grant_access(
        owner_user_id,
        auth.uid(),
        feature_key,
        'view',
        scope_key,
        war_id,
        kingdom_id
    )
);

DROP POLICY IF EXISTS "fet_select_scoped" ON public.feature_event_timers;
CREATE POLICY "fet_select_scoped" ON public.feature_event_timers
FOR SELECT TO authenticated
USING (
    owner_user_id = auth.uid()
    OR public.check_data_share_grant_access(
        owner_user_id,
        auth.uid(),
        feature_key,
        'view',
        'all',
        war_id,
        kingdom_id
    )
);

-- Update has_hierarchical_feature_access to also respect check_data_share_grant_access
CREATE OR REPLACE FUNCTION public.has_hierarchical_feature_access(
    p_feature_key TEXT,
    p_section_key TEXT,
    p_field_key TEXT DEFAULT NULL,
    p_operation TEXT DEFAULT 'view_details',
    p_kingdom_id UUID DEFAULT NULL,
    p_data_owner_id UUID DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_uid UUID;
    v_role TEXT;
    v_feat RECORD;
    v_ent RECORD;
    v_rule RECORD;
BEGIN
    v_uid := auth.uid();
    IF v_uid IS NULL THEN
        RETURN FALSE;
    END IF;

    -- System owner isolation: NEVER bypass p_data_owner_id isolation
    IF public.is_system_owner(v_uid) THEN
        IF p_data_owner_id IS NOT NULL AND p_data_owner_id <> v_uid THEN
            RETURN FALSE;
        END IF;
        RETURN TRUE;
    END IF;

    IF p_kingdom_id IS NOT NULL THEN
        SELECT role INTO v_role
        FROM public.kingdom_memberships
        WHERE kingdom_id = p_kingdom_id
          AND user_id = v_uid
          AND membership_status = 'active'
        LIMIT 1;
        IF v_role IS NULL THEN
            RETURN FALSE;
        END IF;
    ELSE
        SELECT role INTO v_role FROM public.user_roles WHERE user_id = v_uid LIMIT 1;
    END IF;

    IF v_role IN ('assistant_coordinator', 'temporary_player', 'external_player', 'temporary_external') THEN
        RETURN FALSE;
    END IF;

    SELECT * INTO v_feat FROM public.feature_definitions WHERE feature_key = p_feature_key;
    IF NOT FOUND OR NOT v_feat.is_globally_enabled OR NOT v_feat.is_visible OR NOT v_feat.is_backend_ready THEN
        RETURN FALSE;
    END IF;

    IF v_role IS NOT NULL AND NOT (v_role = ANY(v_feat.allowed_roles)) THEN
        RETURN FALSE;
    END IF;

    IF p_kingdom_id IS NOT NULL THEN
        SELECT * INTO v_ent
        FROM public.kingdom_feature_entitlements
        WHERE feature_key = p_feature_key AND kingdom_id = p_kingdom_id;
        IF FOUND AND (
            NOT v_ent.is_enabled
            OR NOT v_ent.is_visible
            OR (v_ent.allowed_roles IS NOT NULL AND v_role IS NOT NULL AND NOT (v_role = ANY(v_ent.allowed_roles)))
            OR (v_ent.target_player_ids IS NOT NULL AND NOT (v_uid = ANY(v_ent.target_player_ids)))
        ) THEN
            RETURN FALSE;
        END IF;
    END IF;

    SELECT * INTO v_rule
    FROM public.feature_hierarchical_rules r
    WHERE r.feature_key = p_feature_key
      AND r.section_key = p_section_key
      AND (r.field_key IS NOT DISTINCT FROM p_field_key OR r.field_key IS NULL)
      AND (r.kingdom_id IS NULL OR r.kingdom_id = p_kingdom_id)
      AND (r.role_key IS NULL OR r.role_key = v_role)
      AND (r.target_user_id IS NULL OR r.target_user_id = v_uid)
    ORDER BY
      (r.target_user_id IS NOT NULL) DESC,
      (r.field_key IS NOT NULL) DESC,
      (r.kingdom_id IS NOT NULL) DESC,
      (r.role_key IS NOT NULL) DESC
    LIMIT 1;

    IF FOUND THEN
        IF NOT v_rule.can_open_section THEN
            RETURN FALSE;
        END IF;
        IF p_operation IS NOT NULL AND NOT (p_operation = ANY(v_rule.allowed_operations)) THEN
            RETURN FALSE;
        END IF;
    END IF;

    IF p_data_owner_id IS NOT NULL AND p_data_owner_id <> v_uid THEN
        RETURN public.check_data_share_grant_access(
            p_data_owner_id,
            v_uid,
            p_feature_key,
            COALESCE(p_operation, 'view'),
            'all',
            NULL,
            p_kingdom_id
        );
    END IF;

    RETURN TRUE;
END;
$$;

-- ----------------------------------------------------------------------------
-- 3. Harden upsert_feature_value with Full Backend Validation
-- ----------------------------------------------------------------------------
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

    IF p_owner_user_id IS NULL OR p_kingdom_id IS NULL OR p_feature_key IS NULL THEN
        RAISE EXCEPTION 'Missing required parameters';
    END IF;

    -- Validate kingdom membership isolation for both owner and actor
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

    -- Validate feature registry status
    SELECT * INTO v_feat FROM public.feature_definitions WHERE feature_key = p_feature_key;
    IF NOT FOUND OR NOT v_feat.is_globally_enabled OR NOT v_feat.is_backend_ready THEN
        RAISE EXCEPTION 'Feature not available or backend not ready';
    END IF;

    -- Validate kingdom feature entitlement
    SELECT * INTO v_ent
    FROM public.kingdom_feature_entitlements
    WHERE feature_key = p_feature_key AND kingdom_id = p_kingdom_id;
    IF FOUND AND NOT v_ent.is_enabled THEN
        RAISE EXCEPTION 'Feature disabled for this kingdom';
    END IF;

    -- Validate war context & war_type compatibility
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

    -- Validate multiplier against allowed_multipliers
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

    -- Validate raw input, decimal rules, overflow, and min/max constraints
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

    -- Verify authorization using Explicit-Deny-First evaluator
    IF p_owner_user_id <> v_actor THEN
        IF NOT public.check_data_share_grant_access(
            p_owner_user_id,
            v_actor,
            p_feature_key,
            'edit_others',
            p_scope_key,
            p_war_id,
            p_kingdom_id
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

REVOKE ALL ON FUNCTION public.upsert_feature_value(UUID, UUID, TEXT, TEXT, NUMERIC, NUMERIC, TEXT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.upsert_feature_value(UUID, UUID, TEXT, TEXT, NUMERIC, NUMERIC, TEXT, TEXT, TEXT) TO authenticated;

-- ----------------------------------------------------------------------------
-- 4. Per-Column Opponent Permissions + Server-Derived Enforcement
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.check_opponent_column_permission(
    p_kingdom_id UUID,
    p_war_id TEXT,
    p_opponent_id UUID,
    p_table_id UUID,
    p_column_id TEXT,
    p_operation TEXT DEFAULT 'insert',
    p_target_entry_actor_id UUID DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_uid UUID;
    v_role TEXT;
    v_table RECORD;
    v_col_perm JSONB;
    v_user_perm JSONB;
    v_role_perm JSONB;
    v_op TEXT := COALESCE(NULLIF(p_operation, ''), 'insert');
    v_col_exists BOOLEAN := FALSE;
    v_has_allow BOOLEAN := FALSE;
    v_scope_col TEXT;
BEGIN
    v_uid := auth.uid();
    IF v_uid IS NULL OR p_kingdom_id IS NULL THEN
        RETURN FALSE;
    END IF;

    -- System owner isolation: platform owner does not edit kingdom war opponent data
    IF public.is_system_owner(v_uid) THEN
        RETURN FALSE;
    END IF;

    -- Actor must be an active member of this kingdom
    SELECT role INTO v_role
    FROM public.kingdom_memberships
    WHERE kingdom_id = p_kingdom_id
      AND user_id = v_uid
      AND membership_status = 'active'
    LIMIT 1;
    IF v_role IS NULL THEN
        RETURN FALSE;
    END IF;

    -- Check explicit deny on table or column via data_share_grants first
    IF p_table_id IS NOT NULL THEN
        v_scope_col := 'table:' || p_table_id::text || ':col:' || COALESCE(p_column_id, 'default');
        IF EXISTS (
            SELECT 1 FROM public.data_share_grants d
            WHERE d.grantee_user_id = v_uid
              AND d.feature_key IN ('opponent_data', 'war_opponent_entries')
              AND d.explicit_deny = TRUE
              AND d.revoked_at IS NULL
              AND (d.expires_at IS NULL OR d.expires_at > now())
              AND (d.war_id IS NULL OR p_war_id IS NULL OR d.war_id = p_war_id)
              AND (d.scope_key IN ('all', 'table:' || p_table_id::text, v_scope_col))
        ) THEN
            RETURN FALSE;
        END IF;
    END IF;

    -- Validate table ownership & war binding when p_table_id is supplied
    IF p_table_id IS NOT NULL THEN
        SELECT * INTO v_table
        FROM public.coordinator_custom_tables
        WHERE id = p_table_id;

        IF NOT FOUND OR v_table.kingdom_id IS DISTINCT FROM p_kingdom_id THEN
            RETURN FALSE;
        END IF;

        IF v_table.war_id IS NOT NULL AND p_war_id IS NOT NULL AND v_table.war_id IS DISTINCT FROM p_war_id THEN
            RETURN FALSE;
        END IF;

        -- Ensure column_id exists in columns_json when columns_json is defined
        IF jsonb_typeof(v_table.columns_json) = 'array' AND jsonb_array_length(v_table.columns_json) > 0 THEN
            SELECT EXISTS (
                SELECT 1
                FROM jsonb_array_elements(v_table.columns_json) c
                WHERE (c ->> 'column_id') = p_column_id
                   OR (c ->> 'id') = p_column_id
                   OR (c ->> 'feature_key') = p_column_id
            ) INTO v_col_exists;
            IF NOT v_col_exists AND COALESCE(p_column_id, 'default') <> 'default' THEN
                RETURN FALSE;
            END IF;
        END IF;

        -- Check per-column explicit deny inside column_permissions_json
        v_col_perm := v_table.column_permissions_json -> COALESCE(p_column_id, 'default');
        IF v_col_perm IS NOT NULL AND jsonb_typeof(v_col_perm) = 'object' THEN
            -- Explicit deny for this user on this column
            v_user_perm := v_col_perm -> 'users' -> v_uid::text;
            IF v_user_perm IS NOT NULL AND jsonb_typeof(v_user_perm) = 'object' THEN
                IF COALESCE((v_user_perm ->> 'explicit_deny')::boolean, FALSE) = TRUE
                   AND COALESCE((v_user_perm ->> 'revoked')::boolean, FALSE) = FALSE
                   AND ((v_user_perm ->> 'expires_at') IS NULL OR (v_user_perm ->> 'expires_at')::timestamptz > now()) THEN
                    RETURN FALSE;
                END IF;
            END IF;
        END IF;
    END IF;

    -- Kingdom management access (kingdom_owner, coordinator, or delegated assistant_coordinator)
    IF public.has_kingdom_management_access(p_kingdom_id, 'manage_opponent_data') THEN
        RETURN TRUE;
    END IF;

    -- Delegated player/member access via column_permissions_json on coordinator_custom_tables
    IF p_table_id IS NOT NULL AND v_col_perm IS NOT NULL AND jsonb_typeof(v_col_perm) = 'object' THEN
        -- 4a. User-specific column grant
        IF v_user_perm IS NOT NULL AND jsonb_typeof(v_user_perm) = 'object' THEN
            IF COALESCE((v_user_perm ->> 'revoked')::boolean, FALSE) = FALSE
               AND COALESCE((v_user_perm ->> 'explicit_deny')::boolean, FALSE) = FALSE
               AND ((v_user_perm ->> 'expires_at') IS NULL OR (v_user_perm ->> 'expires_at')::timestamptz > now()) THEN
                IF (
                    (v_op = 'view' AND COALESCE((v_user_perm ->> 'can_view')::boolean, TRUE))
                    OR (v_op = 'insert' AND COALESCE((v_user_perm ->> 'can_insert')::boolean, FALSE))
                    OR (v_op = 'edit_own' AND COALESCE((v_user_perm ->> 'can_edit_own')::boolean, FALSE) AND (p_target_entry_actor_id IS NULL OR p_target_entry_actor_id = v_uid))
                    OR (v_op = 'edit_others' AND COALESCE((v_user_perm ->> 'can_edit_others')::boolean, FALSE))
                    OR (v_op = 'review' AND COALESCE((v_user_perm ->> 'can_review_approve')::boolean, FALSE))
                    OR (v_op = 'manage' AND COALESCE((v_user_perm ->> 'can_manage_permissions')::boolean, FALSE))
                ) THEN
                    v_has_allow := TRUE;
                END IF;
            END IF;
        END IF;

        -- 4b. Role-based column grant
        IF NOT v_has_allow THEN
            v_role_perm := v_col_perm -> 'roles' -> v_role;
            IF v_role_perm IS NOT NULL AND jsonb_typeof(v_role_perm) = 'object' THEN
                IF COALESCE((v_role_perm ->> 'revoked')::boolean, FALSE) = FALSE
                   AND COALESCE((v_role_perm ->> 'explicit_deny')::boolean, FALSE) = FALSE
                   AND ((v_role_perm ->> 'expires_at') IS NULL OR (v_role_perm ->> 'expires_at')::timestamptz > now()) THEN
                    IF (
                        (v_op = 'view' AND COALESCE((v_role_perm ->> 'can_view')::boolean, TRUE))
                        OR (v_op = 'insert' AND COALESCE((v_role_perm ->> 'can_insert')::boolean, FALSE))
                        OR (v_op = 'edit_own' AND COALESCE((v_role_perm ->> 'can_edit_own')::boolean, FALSE) AND (p_target_entry_actor_id IS NULL OR p_target_entry_actor_id = v_uid))
                        OR (v_op = 'edit_others' AND COALESCE((v_role_perm ->> 'can_edit_others')::boolean, FALSE))
                        OR (v_op = 'review' AND COALESCE((v_role_perm ->> 'can_review_approve')::boolean, FALSE))
                        OR (v_op = 'manage' AND COALESCE((v_role_perm ->> 'can_manage_permissions')::boolean, FALSE))
                    ) THEN
                        v_has_allow := TRUE;
                    END IF;
                END IF;
            END IF;
        END IF;

        -- 4c. Template-linked column grant (permission_templates)
        IF NOT v_has_allow AND (v_col_perm ? 'template_ids') AND jsonb_typeof(v_col_perm -> 'template_ids') = 'array' THEN
            SELECT EXISTS (
                SELECT 1
                FROM public.permission_templates pt
                WHERE pt.kingdom_id = p_kingdom_id
                  AND pt.is_active = TRUE
                  AND pt.id::text IN (SELECT jsonb_array_elements_text(v_col_perm -> 'template_ids'))
                  AND (pt.target_role IS NULL OR pt.target_role = v_role)
                  AND (
                      (v_op = 'view' AND COALESCE((pt.permissions_json -> 'opponent_columns' ->> 'can_view')::boolean, FALSE))
                      OR (v_op = 'insert' AND COALESCE((pt.permissions_json -> 'opponent_columns' ->> 'can_insert')::boolean, FALSE))
                      OR (v_op = 'edit_own' AND COALESCE((pt.permissions_json -> 'opponent_columns' ->> 'can_edit_own')::boolean, FALSE))
                      OR (v_op = 'edit_others' AND COALESCE((pt.permissions_json -> 'opponent_columns' ->> 'can_edit_others')::boolean, FALSE))
                      OR (v_op = 'review' AND COALESCE((pt.permissions_json -> 'opponent_columns' ->> 'can_review_approve')::boolean, FALSE))
                      OR (v_op = 'manage' AND COALESCE((pt.permissions_json -> 'opponent_columns' ->> 'can_manage_permissions')::boolean, FALSE))
                  )
            ) INTO v_has_allow;
        END IF;
    END IF;

    -- 4d. Check data_share_grants for column-level delegation
    IF NOT v_has_allow AND p_table_id IS NOT NULL THEN
        SELECT EXISTS (
            SELECT 1
            FROM public.data_share_grants g
            WHERE g.grantee_user_id = v_uid
              AND g.feature_key IN ('opponent_data', 'war_opponent_entries')
              AND g.explicit_deny = FALSE
              AND g.revoked_at IS NULL
              AND (g.expires_at IS NULL OR g.expires_at > now())
              AND (g.war_id IS NULL OR g.war_id = p_war_id)
              AND g.scope_key IN ('table:' || p_table_id::text, v_scope_col)
              AND (
                  (v_op = 'view' AND (g.can_view = TRUE OR g.access_level IN ('view', 'edit')))
                  OR (v_op = 'insert' AND (g.can_insert = TRUE OR g.access_level = 'edit'))
                  OR (v_op = 'edit_own' AND (g.can_edit_own = TRUE OR g.access_level = 'edit') AND (p_target_entry_actor_id IS NULL OR p_target_entry_actor_id = v_uid))
                  OR (v_op = 'edit_others' AND (g.can_edit_others = TRUE OR g.access_level = 'edit'))
                  OR (v_op = 'review' AND g.can_review_approve = TRUE)
                  OR (v_op = 'manage' AND g.can_manage_permissions = TRUE)
              )
        ) INTO v_has_allow;
    END IF;

    RETURN v_has_allow;
END;
$$;

REVOKE ALL ON FUNCTION public.check_opponent_column_permission(UUID, TEXT, UUID, UUID, TEXT, TEXT, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.check_opponent_column_permission(UUID, TEXT, UUID, UUID, TEXT, TEXT, UUID) TO authenticated;

-- Harden submit_opponent_cell_entry with per-column permissions + anti-spoofing + feature validation
CREATE OR REPLACE FUNCTION public.submit_opponent_cell_entry(
    p_war_id TEXT,
    p_opponent_id UUID,
    p_table_id UUID DEFAULT NULL,
    p_column_id TEXT DEFAULT 'default',
    p_feature_key TEXT DEFAULT 'gold_count',
    p_scope_key TEXT DEFAULT 'all',
    p_raw_input_value NUMERIC DEFAULT 0,
    p_applied_multiplier NUMERIC DEFAULT 1,
    p_entry_kind TEXT DEFAULT 'original',
    p_supersedes_entry_id UUID DEFAULT NULL,
    p_conflict_window_seconds INT DEFAULT 60
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
DECLARE
    v_actor UUID;
    v_dir RECORD;
    v_war RECORD;
    v_feat RECORD;
    v_prev_entry RECORD;
    v_canonical NUMERIC;
    v_recent RECORD;
    v_has_conflict BOOLEAN := FALSE;
    v_review_status TEXT := 'approved';
    v_required_op TEXT := 'insert';
    v_new_id UUID;
    v_min NUMERIC;
    v_max NUMERIC;
BEGIN
    v_actor := auth.uid();
    IF v_actor IS NULL THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT * INTO v_dir FROM public.war_opponents_directory WHERE id = p_opponent_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Opponent not found';
    END IF;

    -- Verify war belongs to same kingdom as opponent (anti-spoofing)
    IF p_war_id IS NOT NULL THEN
        SELECT * INTO v_war FROM public.wars WHERE id = p_war_id;
        IF NOT FOUND OR v_war.kingdom_id IS DISTINCT FROM v_dir.kingdom_id THEN
            RAISE EXCEPTION 'Forbidden: war_id does not match opponent kingdom';
        END IF;
    END IF;

    -- Determine required operation (insert vs correction of own vs correction of others)
    IF p_entry_kind = 'correction' AND p_supersedes_entry_id IS NOT NULL THEN
        SELECT * INTO v_prev_entry
        FROM public.war_opponent_entries
        WHERE id = p_supersedes_entry_id
          AND opponent_id = p_opponent_id;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Supersedes entry not found for this opponent';
        END IF;
        IF v_prev_entry.actor_user_id = v_actor THEN
            v_required_op := 'edit_own';
        ELSE
            v_required_op := 'edit_others';
        END IF;
    END IF;

    IF NOT public.check_opponent_column_permission(
        v_dir.kingdom_id,
        p_war_id,
        p_opponent_id,
        p_table_id,
        p_column_id,
        v_required_op,
        v_prev_entry.actor_user_id
    ) THEN
        RAISE EXCEPTION 'Forbidden: lacks column permission (%) on %', v_required_op, p_column_id;
    END IF;

    -- Validate feature & constraints
    SELECT * INTO v_feat FROM public.feature_definitions WHERE feature_key = p_feature_key;
    IF NOT FOUND OR NOT v_feat.is_globally_enabled OR NOT v_feat.is_backend_ready THEN
        RAISE EXCEPTION 'Feature % is not available or backend not ready', p_feature_key;
    END IF;

    IF p_applied_multiplier IS NULL OR p_applied_multiplier <= 0 THEN
        RAISE EXCEPTION 'Invalid multiplier';
    END IF;

    v_canonical := p_raw_input_value * p_applied_multiplier;
    IF abs(v_canonical) > 999999999999999 THEN
        RAISE EXCEPTION 'Numeric overflow';
    END IF;

    IF v_feat.constraints_json ? 'min' THEN
        v_min := (v_feat.constraints_json ->> 'min')::numeric;
        IF v_canonical < v_min THEN
            RAISE EXCEPTION 'Value % below minimum %', v_canonical, v_min;
        END IF;
    END IF;
    IF v_feat.constraints_json ? 'max' THEN
        v_max := (v_feat.constraints_json ->> 'max')::numeric;
        IF v_canonical > v_max THEN
            RAISE EXCEPTION 'Value % exceeds maximum %', v_canonical, v_max;
        END IF;
    END IF;

    -- Check conflict with another actor within p_conflict_window_seconds
    SELECT * INTO v_recent
    FROM public.war_opponent_entries
    WHERE opponent_id = p_opponent_id
      AND column_id = p_column_id
      AND recorded_at_utc >= (now() - make_interval(secs => GREATEST(0, COALESCE(p_conflict_window_seconds, 60))))
    ORDER BY recorded_at_utc DESC, entry_seq DESC, id DESC
    LIMIT 1;

    IF FOUND AND v_recent.actor_user_id IS DISTINCT FROM v_actor AND v_recent.canonical_value IS DISTINCT FROM v_canonical THEN
        v_has_conflict := TRUE;
        v_review_status := 'conflict';
    ELSIF NOT public.has_kingdom_management_access(v_dir.kingdom_id, 'manage_opponent_data') THEN
        -- Delegated player submissions default to pending review unless manager
        v_review_status := 'pending';
    END IF;

    INSERT INTO public.war_opponent_entries (
        war_id, opponent_id, table_id, column_id, feature_key, scope_key,
        raw_input_value, applied_multiplier, canonical_value,
        canonical_unit, entry_kind, supersedes_entry_id, review_status,
        actor_user_id, recorded_at_utc
    ) VALUES (
        p_war_id, p_opponent_id, p_table_id, p_column_id, p_feature_key, p_scope_key,
        p_raw_input_value, p_applied_multiplier, v_canonical,
        COALESCE(v_feat.canonical_unit, 'unit'), p_entry_kind, p_supersedes_entry_id,
        v_review_status, v_actor, now()
    )
    RETURNING id INTO v_new_id;

    RETURN jsonb_build_object(
        'id', v_new_id,
        'actor_user_id', v_actor,
        'canonical_value', v_canonical,
        'has_conflict', v_has_conflict,
        'review_status', v_review_status
    );
END;
$$;

REVOKE ALL ON FUNCTION public.submit_opponent_cell_entry(TEXT, UUID, UUID, TEXT, TEXT, TEXT, NUMERIC, NUMERIC, TEXT, UUID, INT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.submit_opponent_cell_entry(TEXT, UUID, UUID, TEXT, TEXT, TEXT, NUMERIC, NUMERIC, TEXT, UUID, INT) TO authenticated;

-- Review/Approve RPC for opponent entries
CREATE OR REPLACE FUNCTION public.review_opponent_cell_entry(
    p_entry_id UUID,
    p_new_status TEXT
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
DECLARE
    v_actor UUID;
    v_entry RECORD;
    v_dir RECORD;
BEGIN
    v_actor := auth.uid();
    IF v_actor IS NULL THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;
    IF p_new_status NOT IN ('pending', 'approved', 'conflict') THEN
        RAISE EXCEPTION 'Invalid review_status: %', p_new_status;
    END IF;

    SELECT * INTO v_entry FROM public.war_opponent_entries WHERE id = p_entry_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Entry not found';
    END IF;

    SELECT * INTO v_dir FROM public.war_opponents_directory WHERE id = v_entry.opponent_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Opponent not found';
    END IF;

    IF NOT public.check_opponent_column_permission(
        v_dir.kingdom_id,
        v_entry.war_id,
        v_entry.opponent_id,
        v_entry.table_id,
        v_entry.column_id,
        'review',
        v_entry.actor_user_id
    ) THEN
        RAISE EXCEPTION 'Forbidden: lacks review permission';
    END IF;

    UPDATE public.war_opponent_entries
    SET review_status = p_new_status
    WHERE id = p_entry_id;

    RETURN jsonb_build_object(
        'id', p_entry_id,
        'review_status', p_new_status,
        'reviewed_by', v_actor,
        'reviewed_at_utc', now()
    );
END;
$$;

REVOKE ALL ON FUNCTION public.review_opponent_cell_entry(UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.review_opponent_cell_entry(UUID, TEXT) TO authenticated;

-- Align war_opponent_entries RLS with per-column permissions
DROP POLICY IF EXISTS "woe_manage_coordinator" ON public.war_opponent_entries;
DROP POLICY IF EXISTS "woe_select_scoped" ON public.war_opponent_entries;
CREATE POLICY "woe_select_scoped" ON public.war_opponent_entries
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1
        FROM public.war_opponents_directory d
        WHERE d.id = war_opponent_entries.opponent_id
          AND public.check_opponent_column_permission(
              d.kingdom_id,
              war_opponent_entries.war_id,
              war_opponent_entries.opponent_id,
              war_opponent_entries.table_id,
              war_opponent_entries.column_id,
              'view',
              war_opponent_entries.actor_user_id
          )
    )
);

DROP POLICY IF EXISTS "woe_insert_scoped" ON public.war_opponent_entries;
CREATE POLICY "woe_insert_scoped" ON public.war_opponent_entries
FOR INSERT TO authenticated
WITH CHECK (
    actor_user_id = auth.uid()
    AND EXISTS (
        SELECT 1
        FROM public.war_opponents_directory d
        WHERE d.id = war_opponent_entries.opponent_id
          AND public.check_opponent_column_permission(
              d.kingdom_id,
              war_opponent_entries.war_id,
              war_opponent_entries.opponent_id,
              war_opponent_entries.table_id,
              war_opponent_entries.column_id,
              'insert',
              auth.uid()
          )
    )
);

DROP POLICY IF EXISTS "woe_update_review_scoped" ON public.war_opponent_entries;
CREATE POLICY "woe_update_review_scoped" ON public.war_opponent_entries
FOR UPDATE TO authenticated
USING (
    EXISTS (
        SELECT 1
        FROM public.war_opponents_directory d
        WHERE d.id = war_opponent_entries.opponent_id
          AND public.check_opponent_column_permission(
              d.kingdom_id,
              war_opponent_entries.war_id,
              war_opponent_entries.opponent_id,
              war_opponent_entries.table_id,
              war_opponent_entries.column_id,
              'review',
              war_opponent_entries.actor_user_id
          )
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1
        FROM public.war_opponents_directory d
        WHERE d.id = war_opponent_entries.opponent_id
          AND public.check_opponent_column_permission(
              d.kingdom_id,
              war_opponent_entries.war_id,
              war_opponent_entries.opponent_id,
              war_opponent_entries.table_id,
              war_opponent_entries.column_id,
              'review',
              war_opponent_entries.actor_user_id
          )
    )
);

COMMIT;
