-- ============================================================================
-- Migration: 20261204000006_hierarchical_feature_permissions.sql
-- Purpose (Mandatory Appendix — Hierarchical Feature, Section & Field Permissions):
--   1. توسيع feature_definitions بـ lifecycle_tier و sections_schema.
--   2. إنشاء feature_hierarchical_rules للتحكم الهرمي: ميزة -> قسم -> حقل -> عملية.
--   3. إنشاء feature_permission_audit_log لتوثيق تغييرات الأونر وإصداراتها.
--   4. دالة get_feature_sections_metadata التي ترجع عناوين الأقسام وحالة القفل فقط
--      دون جلب محتويات الأقسام المحجوبة، ودالة has_hierarchical_feature_access.
-- ============================================================================

BEGIN;

ALTER TABLE public.feature_definitions
    ADD COLUMN IF NOT EXISTS lifecycle_tier TEXT NOT NULL DEFAULT 'core'
        CHECK (lifecycle_tier IN ('core', 'optional', 'experimental', 'deferred')),
    ADD COLUMN IF NOT EXISTS sections_schema JSONB NOT NULL DEFAULT '[]'::jsonb;

CREATE TABLE IF NOT EXISTS public.feature_hierarchical_rules (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    feature_key TEXT NOT NULL REFERENCES public.feature_definitions(feature_key) ON DELETE CASCADE,
    section_key TEXT NOT NULL,
    field_key TEXT, -- NULL يعني القاعدة على مستوى القسم كله
    kingdom_id UUID REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    role_key TEXT,
    target_user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
    is_title_visible BOOLEAN NOT NULL DEFAULT TRUE,
    can_open_section BOOLEAN NOT NULL DEFAULT FALSE,
    allowed_operations TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
    version INT NOT NULL DEFAULT 1,
    updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_fhr_lookup
    ON public.feature_hierarchical_rules (feature_key, section_key, kingdom_id, role_key);

ALTER TABLE public.feature_hierarchical_rules ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "fhr_owner_manage" ON public.feature_hierarchical_rules;
CREATE POLICY "fhr_owner_manage" ON public.feature_hierarchical_rules
FOR ALL TO authenticated
USING (public.is_system_owner(auth.uid()))
WITH CHECK (public.is_system_owner(auth.uid()));

DROP POLICY IF EXISTS "fhr_member_select_scoped" ON public.feature_hierarchical_rules;
CREATE POLICY "fhr_member_select_scoped" ON public.feature_hierarchical_rules
FOR SELECT TO authenticated
USING (
    kingdom_id IS NULL
    OR EXISTS (
        SELECT 1 FROM public.kingdom_memberships km
        WHERE km.kingdom_id = feature_hierarchical_rules.kingdom_id
          AND km.user_id = auth.uid()
          AND km.membership_status = 'active'
    )
);

CREATE TABLE IF NOT EXISTS public.feature_permission_audit_log (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    feature_key TEXT NOT NULL,
    section_key TEXT,
    field_key TEXT,
    actor_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    change_summary TEXT NOT NULL,
    snapshot_before JSONB,
    snapshot_after JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.feature_permission_audit_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "fpal_owner_select" ON public.feature_permission_audit_log;
CREATE POLICY "fpal_owner_select" ON public.feature_permission_audit_log
FOR SELECT TO authenticated
USING (public.is_system_owner(auth.uid()));

DROP POLICY IF EXISTS "fpal_owner_insert" ON public.feature_permission_audit_log;
CREATE POLICY "fpal_owner_insert" ON public.feature_permission_audit_log
FOR INSERT TO authenticated
WITH CHECK (public.is_system_owner(auth.uid()));

-- دالة موحدة لفحص الصلاحية الهرمية في Backend (تتحقق من العضوية الموثوقة + المنع الافتراضي)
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

    IF public.is_system_owner(v_uid) THEN
        RETURN TRUE;
    END IF;

    -- التحقق من العضوية الفعلية في المملكة من جدول kingdom_memberships (لا يوثق بمدخل العميل)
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

    -- رفض الأدوار المؤجلة غير المعتمدة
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

    -- فحص القاعدة الهرمية الأدق (المستخدم -> الدور+المملكة -> الدور العام)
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

    -- فصل إتاحة الأونر عن موافقة اللاعب عند الوصول لبيانات لاعب آخر
    IF p_data_owner_id IS NOT NULL AND p_data_owner_id <> v_uid THEN
        IF NOT public.has_data_share_access(
            p_data_owner_id,
            p_section_key,
            CASE WHEN p_operation IN ('edit', 'approve', 'manage') THEN 'edit' ELSE 'view' END,
            NULL
        ) THEN
            RETURN FALSE;
        END IF;
    END IF;

    RETURN TRUE;
END;
$$;

-- دالة إرجاع بيانات وصفية آمنة لعناوين الأقسام دون جلب محتويات الأقسام المحجوبة
CREATE OR REPLACE FUNCTION public.get_feature_sections_metadata(
    p_feature_key TEXT,
    p_kingdom_id UUID DEFAULT NULL
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_feat RECORD;
    v_sec JSONB;
    v_out JSONB := '[]'::jsonb;
    v_sec_key TEXT;
    v_can_open BOOLEAN;
BEGIN
    SELECT * INTO v_feat FROM public.feature_definitions WHERE feature_key = p_feature_key;
    IF NOT FOUND OR NOT v_feat.is_globally_enabled OR NOT v_feat.is_visible THEN
        RETURN '[]'::jsonb;
    END IF;

    FOR v_sec IN SELECT * FROM jsonb_array_elements(v_feat.sections_schema)
    LOOP
        v_sec_key := v_sec->>'section_key';
        v_can_open := public.has_hierarchical_feature_access(
            p_feature_key, v_sec_key, NULL, 'open_section', p_kingdom_id, NULL
        );
        v_out := v_out || jsonb_build_object(
            'section_key', v_sec_key,
            'display_name', v_sec->>'display_name',
            'is_title_visible', TRUE,
            'can_open', v_can_open
        );
    END LOOP;

    RETURN v_out;
END;
$$;

REVOKE ALL ON FUNCTION public.has_hierarchical_feature_access(TEXT, TEXT, TEXT, TEXT, UUID, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.has_hierarchical_feature_access(TEXT, TEXT, TEXT, TEXT, UUID, UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.get_feature_sections_metadata(TEXT, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_feature_sections_metadata(TEXT, UUID) TO authenticated;

COMMIT;
