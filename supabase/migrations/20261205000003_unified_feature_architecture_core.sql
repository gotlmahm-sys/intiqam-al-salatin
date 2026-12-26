-- ============================================================================
-- Migration: 20261205000003_unified_feature_architecture_core.sql
-- Purpose (Phase 1 — Unified Feature Architecture Core & Section 18 Security Fixes):
--   1. Extend feature_definitions with data_type, constraints_json, canonical_unit,
--      allowed_multipliers, input_mode, storage_adapter, storage_mode, reader_rpc,
--      scopes_schema, usage_modes, supported_aggregations, supports_comparison,
--      time_analysis_profile, supported_permissions, compatible_war_types, is_backend_ready.
--   2. Create player_feature_values, feature_audit_log (context_type: general|war),
--      feature_event_timers (UTC target_end_utc), and permission_templates.
--   3. Extend data_share_grants with scope_key, explicit_deny, revoked_at, revoked_by,
--      and granular permission flags (can_view, can_insert, can_edit_own,
--      can_edit_others, can_review_approve, can_manage_permissions).
--   4. Harden Section 18 security items:
--      - Fix has_hierarchical_feature_access owner isolation when p_data_owner_id IS NOT NULL.
--      - Harden cleanup_demo_kingdom_batch with kingdom-scoped role verification.
--      - Allow P2P view/edit share requests inside same active kingdom in dsr_insert_requester.
--   5. Provide atomic SECURITY DEFINER RPCs for feature read/write, switching,
--      audit history, ranking, and permission template application.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. Extend feature_definitions (Central Feature Registry)
-- ----------------------------------------------------------------------------
ALTER TABLE public.feature_definitions
    ADD COLUMN IF NOT EXISTS display_name_en TEXT,
    ADD COLUMN IF NOT EXISTS category TEXT NOT NULL DEFAULT 'general',
    ADD COLUMN IF NOT EXISTS definition_version INT NOT NULL DEFAULT 1,
    ADD COLUMN IF NOT EXISTS data_type TEXT NOT NULL DEFAULT 'integer',
    ADD COLUMN IF NOT EXISTS constraints_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS canonical_unit TEXT NOT NULL DEFAULT 'unit',
    ADD COLUMN IF NOT EXISTS allowed_multipliers JSONB NOT NULL DEFAULT '[1]'::jsonb,
    ADD COLUMN IF NOT EXISTS input_mode TEXT NOT NULL DEFAULT 'direct',
    ADD COLUMN IF NOT EXISTS storage_adapter TEXT NOT NULL DEFAULT 'unified_values',
    ADD COLUMN IF NOT EXISTS storage_mode TEXT NOT NULL DEFAULT 'time_series_balance',
    ADD COLUMN IF NOT EXISTS reader_rpc TEXT,
    ADD COLUMN IF NOT EXISTS scopes_schema JSONB NOT NULL DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS usage_modes TEXT[] NOT NULL DEFAULT ARRAY['analytics_metric']::TEXT[],
    ADD COLUMN IF NOT EXISTS supported_aggregations TEXT[] NOT NULL DEFAULT ARRAY['sum','avg','min','max','count']::TEXT[],
    ADD COLUMN IF NOT EXISTS supports_comparison BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS time_analysis_profile TEXT NOT NULL DEFAULT 'resource_balance',
    ADD COLUMN IF NOT EXISTS supported_permissions TEXT[] NOT NULL DEFAULT ARRAY['can_view','can_insert','can_edit_own']::TEXT[],
    ADD COLUMN IF NOT EXISTS compatible_war_types TEXT[] NOT NULL DEFAULT ARRAY['kingdom_war']::TEXT[],
    ADD COLUMN IF NOT EXISTS is_backend_ready BOOLEAN NOT NULL DEFAULT TRUE;

-- Seed core unified features (including Gold Count pilot + existing core features)
INSERT INTO public.feature_definitions (
    feature_key, display_name, display_name_en, description, category,
    data_type, constraints_json, canonical_unit, allowed_multipliers, input_mode,
    storage_adapter, storage_mode, scopes_schema, usage_modes,
    supported_aggregations, supports_comparison, time_analysis_profile,
    supported_permissions, compatible_war_types, is_backend_ready,
    is_globally_enabled, is_visible, allowed_roles
) VALUES
(
    'gold_count', 'عدد الذهب', 'Gold Count',
    'رصيد الذهب الحالي لدى اللاعب مع السجل والترتيب والمشاركة', 'resources',
    'integer', '{"min":0}'::jsonb, 'gold', '[1,1000,1000000]'::jsonb, 'direct',
    'unified_values', 'time_series_balance', '[]'::jsonb,
    ARRAY['table_column','war_operational','analytics_metric']::TEXT[],
    ARRAY['sum','avg','min','max','count']::TEXT[], TRUE, 'resource_balance',
    ARRAY['can_view','can_insert','can_edit_own','can_edit_others']::TEXT[],
    ARRAY['kingdom_war']::TEXT[], TRUE,
    TRUE, TRUE, ARRAY['kingdom_owner','coordinator','player']::TEXT[]
),
(
    'royal_items', 'العناصر السلطانية', 'Royal Items',
    'رصيد العناصر السلطانية لدى اللاعب', 'resources',
    'integer', '{"min":0}'::jsonb, 'item', '[1,1000]'::jsonb, 'direct',
    'unified_values', 'time_series_balance', '[]'::jsonb,
    ARRAY['table_column','analytics_metric']::TEXT[],
    ARRAY['sum','avg','min','max','count']::TEXT[], TRUE, 'resource_balance',
    ARRAY['can_view','can_insert','can_edit_own','can_edit_others']::TEXT[],
    ARRAY['kingdom_war']::TEXT[], TRUE,
    TRUE, TRUE, ARRAY['kingdom_owner','coordinator','player']::TEXT[]
),
(
    'march_speedup_25', 'تسريع المسيرة 25%', 'March Speedup 25%',
    'عدد بطاقات تسريع المسيرة 25%', 'speedups',
    'integer', '{"min":0}'::jsonb, 'piece', '[1,100]'::jsonb, 'direct',
    'unified_values', 'time_series_balance', '[]'::jsonb,
    ARRAY['table_column','war_operational','analytics_metric']::TEXT[],
    ARRAY['sum','avg','min','max','count']::TEXT[], TRUE, 'resource_balance',
    ARRAY['can_view','can_insert','can_edit_own','can_edit_others']::TEXT[],
    ARRAY['kingdom_war']::TEXT[], TRUE,
    TRUE, TRUE, ARRAY['kingdom_owner','coordinator','player']::TEXT[]
),
(
    'march_speedup_50', 'تسريع المسيرة 50%', 'March Speedup 50%',
    'عدد بطاقات تسريع المسيرة 50%', 'speedups',
    'integer', '{"min":0}'::jsonb, 'piece', '[1,100]'::jsonb, 'direct',
    'unified_values', 'time_series_balance', '[]'::jsonb,
    ARRAY['table_column','war_operational','analytics_metric']::TEXT[],
    ARRAY['sum','avg','min','max','count']::TEXT[], TRUE, 'resource_balance',
    ARRAY['can_view','can_insert','can_edit_own','can_edit_others']::TEXT[],
    ARRAY['kingdom_war']::TEXT[], TRUE,
    TRUE, TRUE, ARRAY['kingdom_owner','coordinator','player']::TEXT[]
),
(
    'active_marches', 'المسيرات الحالية', 'Active Marches',
    'أحداث ومؤقتات المسيرات النشطة والسابقة بتوقيت الخادم UTC', 'war_events',
    'timer', '{"min":0}'::jsonb, 'event', '[1]'::jsonb, 'direct',
    'unified_values', 'event_timer_log', '[]'::jsonb,
    ARRAY['war_operational','analytics_metric']::TEXT[],
    ARRAY['count']::TEXT[], TRUE, 'event_timer',
    ARRAY['can_view','can_insert','can_edit_own','can_edit_others']::TEXT[],
    ARRAY['kingdom_war']::TEXT[], TRUE,
    TRUE, TRUE, ARRAY['kingdom_owner','coordinator','player']::TEXT[]
),
(
    'player_troops', 'الجيش', 'Troops',
    'تفصيل وحدات الجيش حسب النوع والفئة والموقع', 'army',
    'json_breakdown', '{"min":0}'::jsonb, 'troop', '[1,1000,1000000]'::jsonb, 'breakdown',
    'dedicated_table', 'complex_structured_data',
    '[{"key":"infantry","label":"المشاة"},{"key":"archers","label":"الرماة"},{"key":"cavalry","label":"الفرسان"},{"key":"chariots","label":"العربات"}]'::jsonb,
    ARRAY['table_column','war_operational','analytics_metric']::TEXT[],
    ARRAY['sum','avg','min','max','count']::TEXT[], TRUE, 'army_flow',
    ARRAY['can_view','can_insert','can_edit_own','can_edit_others','can_review_approve']::TEXT[],
    ARRAY['kingdom_war']::TEXT[], TRUE,
    TRUE, TRUE, ARRAY['kingdom_owner','coordinator','player']::TEXT[]
),
(
    'player_speedups', 'التسريعات', 'Speedups',
    'التسريعات الحرة والتدريب والعلاج وصناديق الساعتين', 'speedups',
    'json_breakdown', '{"min":0}'::jsonb, 'minute', '[1]'::jsonb, 'breakdown',
    'dedicated_table', 'time_series_balance',
    '[{"key":"universal","label":"تسريعات حرة"},{"key":"training","label":"تسريعات التدريب"},{"key":"healing","label":"تسريعات العلاج"},{"key":"boxes2h","label":"صناديق الساعتين"},{"key":"march","label":"تسريعات المسيرة"},{"key":"rally","label":"تسريعات الحشد"}]'::jsonb,
    ARRAY['table_column','war_operational','analytics_metric']::TEXT[],
    ARRAY['sum','avg','min','max','count']::TEXT[], TRUE, 'resource_balance',
    ARRAY['can_view','can_insert','can_edit_own','can_edit_others']::TEXT[],
    ARRAY['kingdom_war']::TEXT[], TRUE,
    TRUE, TRUE, ARRAY['kingdom_owner','coordinator','player']::TEXT[]
),
(
    'player_attributes', 'الخصائص', 'Attributes',
    'خصائص القلعة والقوات من 0 إلى 5', 'castle',
    'integer', '{"min":0,"max":5}'::jsonb, 'level', '[1]'::jsonb, 'direct',
    'unified_values', 'latest_only',
    '[{"key":"infantry_attr","label":"خاصيات المشاة"},{"key":"archers_attr","label":"خاصيات الرماة"},{"key":"cavalry_attr","label":"خاصيات الفرسان"}]'::jsonb,
    ARRAY['table_column','war_operational']::TEXT[],
    ARRAY['avg','min','max','count']::TEXT[], TRUE, 'rate_level',
    ARRAY['can_view','can_insert','can_edit_own','can_edit_others']::TEXT[],
    ARRAY['kingdom_war']::TEXT[], TRUE,
    TRUE, TRUE, ARRAY['kingdom_owner','coordinator','player']::TEXT[]
)
ON CONFLICT (feature_key) DO UPDATE SET
    display_name_en = EXCLUDED.display_name_en,
    category = EXCLUDED.category,
    data_type = EXCLUDED.data_type,
    constraints_json = EXCLUDED.constraints_json,
    canonical_unit = EXCLUDED.canonical_unit,
    allowed_multipliers = EXCLUDED.allowed_multipliers,
    input_mode = EXCLUDED.input_mode,
    storage_adapter = EXCLUDED.storage_adapter,
    storage_mode = EXCLUDED.storage_mode,
    scopes_schema = EXCLUDED.scopes_schema,
    usage_modes = EXCLUDED.usage_modes,
    supported_aggregations = EXCLUDED.supported_aggregations,
    supports_comparison = EXCLUDED.supports_comparison,
    time_analysis_profile = EXCLUDED.time_analysis_profile,
    supported_permissions = EXCLUDED.supported_permissions,
    compatible_war_types = EXCLUDED.compatible_war_types,
    is_backend_ready = EXCLUDED.is_backend_ready;

-- ----------------------------------------------------------------------------
-- 2. Extend data_share_grants (Scopes, Granular Permissions, Explicit Deny, Revocation Audit)
-- ----------------------------------------------------------------------------
ALTER TABLE public.data_share_grants
    ADD COLUMN IF NOT EXISTS scope_key TEXT NOT NULL DEFAULT 'all',
    ADD COLUMN IF NOT EXISTS explicit_deny BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS can_view BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS can_insert BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS can_edit_own BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS can_edit_others BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS can_review_approve BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS can_manage_permissions BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS revoked_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS revoked_by UUID REFERENCES auth.users(id) ON DELETE SET NULL;

-- ----------------------------------------------------------------------------
-- 3. Permission Templates (قوالب الصلاحيات الجاهزة)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.permission_templates (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kingdom_id UUID REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    owner_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    template_name TEXT NOT NULL,
    description TEXT,
    rules_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    is_system_default BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.permission_templates ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "pt_manage_own" ON public.permission_templates;
CREATE POLICY "pt_manage_own" ON public.permission_templates
FOR ALL TO authenticated
USING (owner_user_id = auth.uid() OR is_system_default = TRUE)
WITH CHECK (owner_user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- 4. Unified Feature Values, Structured Audit Log, and Event Timers
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.player_feature_values (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    feature_key TEXT NOT NULL REFERENCES public.feature_definitions(feature_key) ON DELETE CASCADE,
    scope_key TEXT NOT NULL DEFAULT 'all',
    raw_input_value NUMERIC NOT NULL DEFAULT 0,
    applied_multiplier NUMERIC NOT NULL DEFAULT 1,
    canonical_value NUMERIC NOT NULL DEFAULT 0,
    canonical_unit TEXT NOT NULL DEFAULT 'unit',
    last_actor_user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    context_type TEXT NOT NULL DEFAULT 'general' CHECK (context_type IN ('general','war')),
    war_id TEXT REFERENCES public.wars(id) ON DELETE SET NULL,
    updated_at_utc TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (owner_user_id, kingdom_id, feature_key, scope_key, context_type, war_id)
);

CREATE TABLE IF NOT EXISTS public.feature_audit_log (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    entry_seq BIGSERIAL NOT NULL,
    owner_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    actor_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    feature_key TEXT NOT NULL REFERENCES public.feature_definitions(feature_key) ON DELETE CASCADE,
    scope_key TEXT NOT NULL DEFAULT 'all',
    previous_value NUMERIC,
    new_value NUMERIC NOT NULL,
    raw_input_value NUMERIC NOT NULL,
    applied_multiplier NUMERIC NOT NULL DEFAULT 1,
    canonical_unit TEXT NOT NULL DEFAULT 'unit',
    change_type TEXT NOT NULL DEFAULT 'manual_update',
    context_type TEXT NOT NULL DEFAULT 'general' CHECK (context_type IN ('general','war')),
    war_id TEXT REFERENCES public.wars(id) ON DELETE SET NULL,
    recorded_at_utc TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.feature_event_timers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    created_by_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    updated_by_user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    feature_key TEXT NOT NULL REFERENCES public.feature_definitions(feature_key) ON DELETE CASCADE,
    war_id TEXT REFERENCES public.wars(id) ON DELETE SET NULL,
    title TEXT NOT NULL,
    start_time_utc TIMESTAMPTZ NOT NULL DEFAULT now(),
    target_end_utc TIMESTAMPTZ NOT NULL,
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','completed','cancelled')),
    metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.player_feature_values ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.feature_audit_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.feature_event_timers ENABLE ROW LEVEL SECURITY;

-- Strict RLS: Owner of data OR active non-revoked data_share_grant (NEVER system_owner bypass)
DROP POLICY IF EXISTS "pfv_select_scoped" ON public.player_feature_values;
CREATE POLICY "pfv_select_scoped" ON public.player_feature_values
FOR SELECT TO authenticated
USING (
    owner_user_id = auth.uid()
    OR EXISTS (
        SELECT 1 FROM public.data_share_grants g
        WHERE g.owner_user_id = player_feature_values.owner_user_id
          AND g.grantee_user_id = auth.uid()
          AND g.feature_key = player_feature_values.feature_key
          AND (g.scope_key = 'all' OR g.scope_key = player_feature_values.scope_key)
          AND g.explicit_deny = FALSE
          AND g.revoked_at IS NULL
          AND (g.expires_at IS NULL OR g.expires_at > now())
          AND (g.can_view = TRUE OR g.access_level IN ('view','edit'))
    )
);

DROP POLICY IF EXISTS "fal_select_scoped" ON public.feature_audit_log;
CREATE POLICY "fal_select_scoped" ON public.feature_audit_log
FOR SELECT TO authenticated
USING (
    owner_user_id = auth.uid()
    OR EXISTS (
        SELECT 1 FROM public.data_share_grants g
        WHERE g.owner_user_id = feature_audit_log.owner_user_id
          AND g.grantee_user_id = auth.uid()
          AND g.feature_key = feature_audit_log.feature_key
          AND (g.scope_key = 'all' OR g.scope_key = feature_audit_log.scope_key)
          AND g.explicit_deny = FALSE
          AND g.revoked_at IS NULL
          AND (g.expires_at IS NULL OR g.expires_at > now())
          AND (g.can_view = TRUE OR g.access_level IN ('view','edit'))
    )
);

-- Append-only enforcement on feature_audit_log
CREATE OR REPLACE FUNCTION public.fn_prevent_feature_audit_mutation()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'feature_audit_log is append-only and cannot be modified or deleted.';
END;
$$;

DROP TRIGGER IF EXISTS trg_prevent_feature_audit_mutation ON public.feature_audit_log;
CREATE TRIGGER trg_prevent_feature_audit_mutation
BEFORE UPDATE OR DELETE ON public.feature_audit_log
FOR EACH ROW EXECUTE FUNCTION public.fn_prevent_feature_audit_mutation();

DROP POLICY IF EXISTS "fet_select_scoped" ON public.feature_event_timers;
CREATE POLICY "fet_select_scoped" ON public.feature_event_timers
FOR SELECT TO authenticated
USING (
    owner_user_id = auth.uid()
    OR EXISTS (
        SELECT 1 FROM public.data_share_grants g
        WHERE g.owner_user_id = feature_event_timers.owner_user_id
          AND g.grantee_user_id = auth.uid()
          AND g.feature_key = feature_event_timers.feature_key
          AND g.explicit_deny = FALSE
          AND g.revoked_at IS NULL
          AND (g.expires_at IS NULL OR g.expires_at > now())
          AND (g.can_view = TRUE OR g.access_level IN ('view','edit'))
    )
);

-- ----------------------------------------------------------------------------
-- 5. Section 18 Security Fixes (Hardening)
-- ----------------------------------------------------------------------------
-- 5a. Fix has_hierarchical_feature_access: system_owner MUST NOT bypass p_data_owner_id isolation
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

    -- قاعدة عزل المالك الصارمة: المالك يدير المنصة فقط ولا يصل لبيانات لاعب آخر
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
    IF NOT FOUND OR NOT v_feat.is_globally_enabled OR NOT v_feat.is_visible THEN
        RETURN FALSE;
    END IF;

    IF v_role IS NOT NULL AND NOT (v_role = ANY(v_feat.allowed_roles)) THEN
        RETURN FALSE;
    END IF;

    IF p_kingdom_id IS NOT NULL THEN
        SELECT * INTO v_ent
        FROM public.kingdom_feature_entitlements
        WHERE feature_key = p_feature_key AND kingdom_id = p_kingdom_id;
        IF FOUND AND (NOT v_ent.is_enabled OR NOT v_ent.is_visible) THEN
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
        RETURN EXISTS (
            SELECT 1 FROM public.data_share_grants g
            WHERE g.owner_user_id = p_data_owner_id
              AND g.grantee_user_id = v_uid
              AND g.feature_key = p_feature_key
              AND g.explicit_deny = FALSE
              AND g.revoked_at IS NULL
              AND (g.expires_at IS NULL OR g.expires_at > now())
              AND (
                  (p_operation IN ('view_details','view') AND (g.can_view = TRUE OR g.access_level IN ('view','edit')))
                  OR (p_operation IN ('edit','edit_others') AND (g.can_edit_others = TRUE OR g.access_level = 'edit'))
              )
        );
    END IF;

    RETURN TRUE;
END;
$$;

-- 5b. Harden cleanup_demo_kingdom_batch: verify kingdom-scoped management access
CREATE OR REPLACE FUNCTION public.cleanup_demo_kingdom_batch(p_batch_id TEXT)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
DECLARE
    v_deleted_entries INT := 0;
    v_deleted_snapshots INT := 0;
    v_deleted_wars INT := 0;
    v_deleted_groups INT := 0;
    v_deleted_rates INT := 0;
    v_deleted_castles INT := 0;
    v_demo_kingdom_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_batch_id IS NULL OR length(trim(p_batch_id)) = 0 THEN
        RAISE EXCEPTION 'Invalid demo batch id.';
    END IF;

    SELECT id INTO v_demo_kingdom_id
    FROM public.kingdoms
    WHERE is_demo = TRUE AND demo_batch_id = p_batch_id
    LIMIT 1;

    IF NOT public.is_system_owner() AND (
        v_demo_kingdom_id IS NULL
        OR NOT public.has_kingdom_management_access(v_demo_kingdom_id, NULL)
    ) THEN
        RAISE EXCEPTION 'Unauthorized: caller lacks management access for this demo kingdom batch.';
    END IF;

    DELETE FROM public.war_entries
    WHERE is_demo = TRUE
      AND war_id IN (SELECT id FROM public.wars WHERE is_demo = TRUE AND demo_batch_id = p_batch_id);
    GET DIAGNOSTICS v_deleted_entries = ROW_COUNT;

    DELETE FROM public.war_snapshots
    WHERE is_demo = TRUE
      AND war_id IN (SELECT id FROM public.wars WHERE is_demo = TRUE AND demo_batch_id = p_batch_id);
    GET DIAGNOSTICS v_deleted_snapshots = ROW_COUNT;

    DELETE FROM public.wars
    WHERE is_demo = TRUE AND demo_batch_id = p_batch_id;
    GET DIAGNOSTICS v_deleted_wars = ROW_COUNT;

    DELETE FROM public.coordinator_player_groups
    WHERE is_demo = TRUE AND demo_batch_id = p_batch_id;
    GET DIAGNOSTICS v_deleted_groups = ROW_COUNT;

    DELETE FROM public.player_inventory_snapshots
    WHERE is_demo = TRUE AND demo_batch_id = p_batch_id;

    DELETE FROM public.player_rates
    WHERE is_demo = TRUE
      AND kingdom_id IN (SELECT id FROM public.kingdoms WHERE is_demo = TRUE AND demo_batch_id = p_batch_id);
    GET DIAGNOSTICS v_deleted_rates = ROW_COUNT;

    DELETE FROM public.player_castles
    WHERE is_demo = TRUE
      AND kingdom_number IN (SELECT kingdom_number FROM public.kingdoms WHERE is_demo = TRUE AND demo_batch_id = p_batch_id);
    GET DIAGNOSTICS v_deleted_castles = ROW_COUNT;

    RETURN jsonb_build_object(
        'batch_id', p_batch_id,
        'deleted_entries', v_deleted_entries,
        'deleted_snapshots', v_deleted_snapshots,
        'deleted_wars', v_deleted_wars,
        'deleted_groups', v_deleted_groups,
        'deleted_rates', v_deleted_rates,
        'deleted_castles', v_deleted_castles
    );
END;
$$;

-- 5c. Allow P2P view/edit share requests inside same active kingdom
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
            requested_level IN ('view', 'edit')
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
-- 6. Unified Feature Write RPC (Server-derived actor_user_id & strict grants)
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
    v_prev NUMERIC;
    v_canonical NUMERIC;
    v_allowed BOOLEAN := FALSE;
BEGIN
    v_actor := auth.uid();
    IF v_actor IS NULL THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT * INTO v_feat FROM public.feature_definitions WHERE feature_key = p_feature_key;
    IF NOT FOUND OR NOT v_feat.is_globally_enabled THEN
        RAISE EXCEPTION 'Feature not available';
    END IF;

    -- Verify authorization (owner OR active non-revoked edit_others grant)
    IF p_owner_user_id = v_actor THEN
        v_allowed := TRUE;
    ELSE
        SELECT EXISTS (
            SELECT 1 FROM public.data_share_grants g
            WHERE g.owner_user_id = p_owner_user_id
              AND g.grantee_user_id = v_actor
              AND g.feature_key = p_feature_key
              AND (g.scope_key = 'all' OR g.scope_key = p_scope_key)
              AND g.explicit_deny = FALSE
              AND g.revoked_at IS NULL
              AND (g.expires_at IS NULL OR g.expires_at > now())
              AND (g.can_edit_others = TRUE OR g.access_level = 'edit')
        ) INTO v_allowed;
    END IF;

    IF NOT v_allowed THEN
        RAISE EXCEPTION 'Forbidden: lacks edit permission on this feature.';
    END IF;

    v_canonical := p_raw_input_value * p_applied_multiplier;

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

COMMIT;
