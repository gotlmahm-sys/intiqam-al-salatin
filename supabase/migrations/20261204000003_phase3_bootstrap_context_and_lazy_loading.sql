-- ============================================================================
-- Migration: 20261204000003_phase3_bootstrap_context_and_lazy_loading.sql
-- Purpose (Phase 3 — get_bootstrap_context RPC for Lazy Loading):
--   إرجاع سياق التشغيل المجمع في استدعاء واحد (الجلسة، الدور، المملكة، الميزات)
--   لمنع الاستعلامات المكررة عند فتح التطبيق.
-- ============================================================================

BEGIN;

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
        jsonb_object_agg(feature_key, (is_globally_enabled AND is_visible)),
        '{}'::jsonb
    ) INTO v_flags
    FROM public.feature_definitions;

    RETURN jsonb_build_object(
        'authenticated', true,
        'user_id', v_uid,
        'email', COALESCE(v_profile.email, ''),
        'account_status', COALESCE(v_profile.account_status, 'pending_approval'),
        'primary_role', v_role,
        'active_kingdom_id', v_kingdom.id,
        'active_kingdom_number', v_kingdom.kingdom_number,
        'active_kingdom_name', v_kingdom.name,
        'feature_flags', v_flags
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_bootstrap_context() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_bootstrap_context() TO authenticated;

COMMIT;
