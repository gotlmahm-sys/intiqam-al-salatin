-- ============================================================================
-- Migration: 20261204000007_fix_rls_snapshots_p2p_bootstrap_groups.sql
-- Purpose (Forward-Only Security & RLS Hardening):
--   1. Prevent resources_summary & speedups_hours column leak from
--      player_inventory_snapshots when only player_troops view is granted.
--   2. Allow P2P player-to-player view data_share_requests within the same
--      active kingdom in dsr_insert_requester.
--   3. Merge kingdom_feature_entitlements (plus allowed_roles and
--      target_player_ids) inside get_bootstrap_context().
--   4. Align coordinator groups, custom tables, and opponent directory RLS
--      with kingdom_owner and delegated (non-expired) assistant_coordinator.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. Column-Safe Scoped Access for player_inventory_snapshots
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS "pis_select_scoped" ON public.player_inventory_snapshots;
CREATE POLICY "pis_select_scoped" ON public.player_inventory_snapshots
FOR SELECT TO authenticated
USING (user_id = auth.uid());

CREATE OR REPLACE FUNCTION public.get_scoped_inventory_snapshots(
    p_target_user_id UUID
)
RETURNS TABLE (
    id UUID,
    user_id UUID,
    kingdom_id UUID,
    castle_uid TEXT,
    troops_total BIGINT,
    troops_breakdown JSONB,
    resources_summary JSONB,
    speedups_hours NUMERIC,
    recorded_at_utc TIMESTAMPTZ,
    note TEXT
)
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_can_troops BOOLEAN := FALSE;
    v_can_resources BOOLEAN := FALSE;
    v_can_speedups BOOLEAN := FALSE;
BEGIN
    IF auth.uid() IS NULL OR p_target_user_id IS NULL THEN
        RETURN;
    END IF;

    v_can_troops := (p_target_user_id = auth.uid())
        OR public.has_data_share_access(p_target_user_id, 'player_troops', 'view', NULL);
    v_can_resources := (p_target_user_id = auth.uid())
        OR public.has_data_share_access(p_target_user_id, 'player_resources', 'view', NULL);
    v_can_speedups := (p_target_user_id = auth.uid())
        OR public.has_data_share_access(p_target_user_id, 'player_speedups', 'view', NULL);

    IF NOT (v_can_troops OR v_can_resources OR v_can_speedups) THEN
        RETURN;
    END IF;

    RETURN QUERY
    SELECT
        pis.id,
        pis.user_id,
        pis.kingdom_id,
        pis.castle_uid,
        CASE WHEN v_can_troops THEN pis.troops_total ELSE NULL::BIGINT END,
        CASE WHEN v_can_troops THEN pis.troops_breakdown ELSE NULL::JSONB END,
        CASE WHEN v_can_resources THEN pis.resources_summary ELSE NULL::JSONB END,
        CASE WHEN v_can_speedups THEN pis.speedups_hours ELSE NULL::NUMERIC END,
        pis.recorded_at_utc,
        pis.note
    FROM public.player_inventory_snapshots pis
    WHERE pis.user_id = p_target_user_id
    ORDER BY pis.recorded_at_utc DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.get_scoped_inventory_snapshots(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_scoped_inventory_snapshots(UUID) TO authenticated;

-- ----------------------------------------------------------------------------
-- 2. Allow P2P player-to-player view data_share_requests in same kingdom
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS "dsr_insert_requester" ON public.data_share_requests;
CREATE POLICY "dsr_insert_requester" ON public.data_share_requests
FOR INSERT TO authenticated
WITH CHECK (
    requester_user_id = auth.uid()
    AND target_user_id <> auth.uid()
    AND (
        public.is_system_owner()
        OR public.has_role('kingdom_owner', kingdom_id)
        OR public.has_role('coordinator', kingdom_id)
        OR (
            requested_level = 'view'
            AND EXISTS (
                SELECT 1
                FROM public.kingdom_memberships km_req
                JOIN public.kingdom_memberships km_tgt
                  ON km_tgt.kingdom_id = km_req.kingdom_id
                WHERE km_req.user_id = auth.uid()
                  AND km_req.kingdom_id = data_share_requests.kingdom_id
                  AND km_req.membership_status = 'active'
                  AND km_tgt.user_id = data_share_requests.target_user_id
                  AND km_tgt.membership_status = 'active'
            )
        )
    )
);

-- ----------------------------------------------------------------------------
-- 3. Merge kingdom_feature_entitlements into get_bootstrap_context()
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_bootstrap_context()
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_uid UUID;
    v_profile RECORD;
    v_membership RECORD;
    v_role TEXT := 'player';
    v_kingdom RECORD;
    v_flags JSONB := '{}'::jsonb;
BEGIN
    v_uid := auth.uid();
    IF v_uid IS NULL THEN
        RETURN jsonb_build_object(
            'authenticated', false,
            'user_id', '',
            'primary_role', 'player',
            'feature_flags', '{}'::jsonb
        );
    END IF;

    SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid;

    SELECT * INTO v_membership
    FROM public.kingdom_memberships
    WHERE user_id = v_uid AND membership_status = 'active'
    ORDER BY created_at DESC
    LIMIT 1;

    IF public.is_system_owner(v_uid) THEN
        v_role := 'owner';
    ELSIF v_membership.role IS NOT NULL THEN
        v_role := v_membership.role;
    ELSE
        SELECT role INTO v_role
        FROM public.user_roles
        WHERE user_id = v_uid
        LIMIT 1;
        v_role := COALESCE(v_role, 'player');
    END IF;

    IF v_membership.kingdom_id IS NOT NULL THEN
        SELECT id, kingdom_number, name INTO v_kingdom
        FROM public.kingdoms
        WHERE id = v_membership.kingdom_id;
    END IF;

    SELECT COALESCE(
        jsonb_object_agg(
            fd.feature_key,
            (
                fd.is_globally_enabled
                AND fd.is_visible
                AND COALESCE(kfe.is_enabled, TRUE)
                AND COALESCE(kfe.is_visible, TRUE)
                AND (
                    v_role = 'owner'
                    OR v_role = ANY(COALESCE(kfe.allowed_roles, fd.allowed_roles))
                )
                AND (
                    kfe.target_player_ids IS NULL
                    OR v_uid = ANY(kfe.target_player_ids)
                )
            )
        ),
        '{}'::jsonb
    ) INTO v_flags
    FROM public.feature_definitions fd
    LEFT JOIN public.kingdom_feature_entitlements kfe
      ON kfe.feature_key = fd.feature_key
     AND kfe.kingdom_id = v_membership.kingdom_id;

    RETURN jsonb_build_object(
        'authenticated', true,
        'user_id', v_uid,
        'primary_role', v_role,
        'active_kingdom_id', v_kingdom.id,
        'active_kingdom_number', v_kingdom.kingdom_number,
        'active_kingdom_name', v_kingdom.name,
        'feature_flags', v_flags,
        'fetched_at_utc', now()
    );
END;
$$;

-- ----------------------------------------------------------------------------
-- 4. Align groups, custom tables & opponents with kingdom_owner + delegated
--    assistant_coordinator permissions
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.has_kingdom_management_access(
    p_kingdom_id UUID,
    p_assistant_perm TEXT DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE sql STABLE AS $$
    SELECT (
        public.is_system_owner()
        OR public.has_role('kingdom_owner', p_kingdom_id)
        OR public.has_role('coordinator', p_kingdom_id)
        OR (
            p_assistant_perm IS NOT NULL
            AND public.has_role('assistant_coordinator', p_kingdom_id)
            AND EXISTS (
                SELECT 1
                FROM public.assistant_permissions ap
                WHERE ap.user_id = auth.uid()
                  AND ap.kingdom_id = p_kingdom_id
                  AND ap.permission_key = p_assistant_perm
                  AND ap.is_granted = TRUE
                  AND (ap.expires_at IS NULL OR ap.expires_at > now())
            )
        )
    );
$$;

REVOKE ALL ON FUNCTION public.has_kingdom_management_access(UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.has_kingdom_management_access(UUID, TEXT) TO authenticated;

DROP POLICY IF EXISTS "cpg_manage_coordinator" ON public.coordinator_player_groups;
CREATE POLICY "cpg_manage_coordinator" ON public.coordinator_player_groups
FOR ALL TO authenticated
USING (public.has_kingdom_management_access(kingdom_id, 'edit_war_matrix'))
WITH CHECK (public.has_kingdom_management_access(kingdom_id, 'edit_war_matrix'));

DROP POLICY IF EXISTS "cgm_manage_coordinator" ON public.coordinator_group_members;
CREATE POLICY "cgm_manage_coordinator" ON public.coordinator_group_members
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1
        FROM public.coordinator_player_groups g
        WHERE g.id = coordinator_group_members.group_id
          AND public.has_kingdom_management_access(g.kingdom_id, 'edit_war_matrix')
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1
        FROM public.coordinator_player_groups g
        WHERE g.id = coordinator_group_members.group_id
          AND public.has_kingdom_management_access(g.kingdom_id, 'edit_war_matrix')
    )
);

DROP POLICY IF EXISTS "st_manage_coordinator" ON public.stat_templates;
CREATE POLICY "st_manage_coordinator" ON public.stat_templates
FOR ALL TO authenticated
USING (public.has_kingdom_management_access(kingdom_id, 'edit_war_matrix'))
WITH CHECK (public.has_kingdom_management_access(kingdom_id, 'edit_war_matrix'));

DROP POLICY IF EXISTS "cct_manage_coordinator" ON public.coordinator_custom_tables;
CREATE POLICY "cct_manage_coordinator" ON public.coordinator_custom_tables
FOR ALL TO authenticated
USING (public.has_kingdom_management_access(kingdom_id, 'edit_war_matrix'))
WITH CHECK (public.has_kingdom_management_access(kingdom_id, 'edit_war_matrix'));

DROP POLICY IF EXISTS "wod_manage_coordinator" ON public.war_opponents_directory;
CREATE POLICY "wod_manage_coordinator" ON public.war_opponents_directory
FOR ALL TO authenticated
USING (public.has_kingdom_management_access(kingdom_id, 'manage_opponent_data'))
WITH CHECK (public.has_kingdom_management_access(kingdom_id, 'manage_opponent_data'));

DROP POLICY IF EXISTS "woe_manage_coordinator" ON public.war_opponent_entries;
CREATE POLICY "woe_manage_coordinator" ON public.war_opponent_entries
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1
        FROM public.war_opponents_directory d
        WHERE d.id = war_opponent_entries.opponent_id
          AND public.has_kingdom_management_access(d.kingdom_id, 'manage_opponent_data')
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1
        FROM public.war_opponents_directory d
        WHERE d.id = war_opponent_entries.opponent_id
          AND public.has_kingdom_management_access(d.kingdom_id, 'manage_opponent_data')
    )
);

COMMIT;
