-- ============================================================================
-- Migration: 20261206000002_registry_complete_metrics_and_rate_limit.sql
-- Purpose (Forward-Only):
--   1. Complete feature_definitions registry with player_castle,
--      player_resources, and opponent_data (11 core platform features).
--   2. Create api_usage_metrics table (owner-only SELECT RLS) + server-side
--      check_and_record_rate_limit() RPC.
--   3. Create get_owner_platform_metrics() RPC returning real aggregated
--      platform counts (NO private player content exposed).
-- ============================================================================

BEGIN;

-- 1. Complete Central Feature Registry
INSERT INTO public.feature_definitions (
    feature_key, display_name, display_name_en, description, category,
    data_type, constraints_json, canonical_unit, allowed_multipliers, input_mode,
    storage_adapter, storage_mode, scopes_schema, usage_modes,
    supported_aggregations, supports_comparison, time_analysis_profile,
    supported_permissions, compatible_war_types, is_backend_ready,
    is_globally_enabled, is_visible, allowed_roles
) VALUES
(
    'player_castle', 'بيانات القلعة', 'Castle Profile',
    'مستوى القلعة والبيانات الأساسية للقلعة', 'castle',
    'integer', '{"min":1,"max":50}'::jsonb, 'level', '[1]'::jsonb, 'direct',
    'dedicated_table', 'latest_only', '[]'::jsonb,
    ARRAY['table_column','analytics_metric']::TEXT[],
    ARRAY['avg','min','max','count']::TEXT[], TRUE, 'rate_level',
    ARRAY['can_view','can_insert','can_edit_own']::TEXT[],
    ARRAY['kingdom_war']::TEXT[], TRUE,
    TRUE, TRUE, ARRAY['kingdom_owner','coordinator','player']::TEXT[]
),
(
    'player_resources', 'الموارد والصناديق', 'Resources & Boxes',
    'الموارد السبعة والصناديق الآمنة وغير الآمنة', 'resources',
    'json_breakdown', '{"min":0}'::jsonb, 'resource', '[1,1000,1000000]'::jsonb, 'breakdown',
    'dedicated_table', 'time_series_balance',
    '[{"key":"food","label":"الطعام"},{"key":"wood","label":"الخشب"},{"key":"iron","label":"الحديد"},{"key":"silver","label":"الفضة"},{"key":"safe_boxes","label":"الصناديق الآمنة"},{"key":"unsafe_boxes","label":"الصناديق غير الآمنة"}]'::jsonb,
    ARRAY['table_column','war_operational','analytics_metric']::TEXT[],
    ARRAY['sum','avg','min','max','count']::TEXT[], TRUE, 'resource_balance',
    ARRAY['can_view','can_insert','can_edit_own','can_edit_others']::TEXT[],
    ARRAY['kingdom_war']::TEXT[], TRUE,
    TRUE, TRUE, ARRAY['kingdom_owner','coordinator','player']::TEXT[]
),
(
    'opponent_data', 'بيانات الخصم', 'Opponent Intelligence',
    'بيانات جداول الخصوم الميدانية مع صلاحيات الأعمدة والتدقيق', 'war_events',
    'json_breakdown', '{"min":0}'::jsonb, 'unit', '[1,1000,1000000]'::jsonb, 'breakdown',
    'dedicated_table', 'time_series_balance', '[]'::jsonb,
    ARRAY['table_column','war_operational','analytics_metric']::TEXT[],
    ARRAY['sum','avg','min','max','count']::TEXT[], TRUE, 'resource_balance',
    ARRAY['can_view','can_insert','can_edit_own','can_edit_others','can_review_approve','can_manage_permissions']::TEXT[],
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

-- 2. API Usage Metrics & Server-Side Rate Limiting
CREATE TABLE IF NOT EXISTS public.api_usage_metrics (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    kingdom_id UUID REFERENCES public.kingdoms(id) ON DELETE SET NULL,
    operation_key TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'ok' CHECK (status IN ('ok', 'rate_limited', 'error')),
    latency_ms INT,
    recorded_at_utc TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_aum_user_op_time
    ON public.api_usage_metrics (user_id, operation_key, recorded_at_utc DESC);
CREATE INDEX IF NOT EXISTS idx_aum_recorded_at
    ON public.api_usage_metrics (recorded_at_utc DESC);

ALTER TABLE public.api_usage_metrics ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "aum_owner_select" ON public.api_usage_metrics;
CREATE POLICY "aum_owner_select" ON public.api_usage_metrics
FOR SELECT TO authenticated
USING (public.is_system_owner(auth.uid()));

-- Server-side rate limit enforcement + metric logging
CREATE OR REPLACE FUNCTION public.check_and_record_rate_limit(
    p_operation_key TEXT,
    p_kingdom_id UUID DEFAULT NULL,
    p_max_requests INT DEFAULT 60,
    p_window_seconds INT DEFAULT 60,
    p_latency_ms INT DEFAULT NULL
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
DECLARE
    v_uid UUID;
    v_recent_count INT;
    v_window INT := GREATEST(1, COALESCE(p_window_seconds, 60));
    v_limit INT := GREATEST(1, COALESCE(p_max_requests, 60));
    v_allowed BOOLEAN := TRUE;
BEGIN
    v_uid := auth.uid();
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT COUNT(*)::INT INTO v_recent_count
    FROM public.api_usage_metrics m
    WHERE m.user_id = v_uid
      AND m.operation_key = p_operation_key
      AND m.recorded_at_utc >= (now() - make_interval(secs => v_window));

    IF v_recent_count >= v_limit THEN
        v_allowed := FALSE;
        INSERT INTO public.api_usage_metrics (
            user_id, kingdom_id, operation_key, status, latency_ms, recorded_at_utc
        ) VALUES (
            v_uid, p_kingdom_id, p_operation_key, 'rate_limited', p_latency_ms, now()
        );
    ELSE
        INSERT INTO public.api_usage_metrics (
            user_id, kingdom_id, operation_key, status, latency_ms, recorded_at_utc
        ) VALUES (
            v_uid, p_kingdom_id, p_operation_key, 'ok', p_latency_ms, now()
        );
    END IF;

    RETURN jsonb_build_object(
        'allowed', v_allowed,
        'operation_key', p_operation_key,
        'recent_count', v_recent_count,
        'limit', v_limit,
        'window_seconds', v_window,
        'remaining', GREATEST(0, v_limit - v_recent_count - (CASE WHEN v_allowed THEN 1 ELSE 0 END)),
        'recorded_at_utc', now()
    );
END;
$$;

REVOKE ALL ON FUNCTION public.check_and_record_rate_limit(TEXT, UUID, INT, INT, INT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.check_and_record_rate_limit(TEXT, UUID, INT, INT, INT) TO authenticated;

-- 3. Owner Platform Metrics RPC (Aggregated counts only, NO player private data)
CREATE OR REPLACE FUNCTION public.get_owner_platform_metrics()
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_uid UUID;
    v_kingdoms INT := 0;
    v_memberships INT := 0;
    v_features INT := 0;
    v_req_24h INT := 0;
    v_rate_limited_24h INT := 0;
    v_avg_latency NUMERIC := 0;
BEGIN
    v_uid := auth.uid();
    IF v_uid IS NULL OR NOT public.is_system_owner(v_uid) THEN
        RAISE EXCEPTION 'Forbidden: owner role required';
    END IF;

    SELECT COUNT(*)::INT INTO v_kingdoms FROM public.kingdoms;
    SELECT COUNT(*)::INT INTO v_memberships FROM public.kingdom_memberships WHERE membership_status = 'active';
    SELECT COUNT(*)::INT INTO v_features FROM public.feature_definitions WHERE is_globally_enabled = TRUE;
    SELECT
        COUNT(*)::INT,
        COUNT(*) FILTER (WHERE status = 'rate_limited')::INT,
        COALESCE(ROUND(AVG(latency_ms), 1), 0)
    INTO v_req_24h, v_rate_limited_24h, v_avg_latency
    FROM public.api_usage_metrics
    WHERE recorded_at_utc >= (now() - interval '24 hours');

    RETURN jsonb_build_object(
        'kingdoms_count', v_kingdoms,
        'active_memberships_count', v_memberships,
        'registered_features_count', v_features,
        'requests_24h', v_req_24h,
        'rate_limited_24h', v_rate_limited_24h,
        'avg_latency_ms_24h', v_avg_latency,
        'rate_limit_active', TRUE,
        'fetched_at_utc', now()
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_owner_platform_metrics() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_owner_platform_metrics() TO authenticated;

COMMIT;
