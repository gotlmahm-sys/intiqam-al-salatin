-- ============================================================================
-- Migration: 20261130000003_feature_registry_and_evolution_targeting.sql
-- Purpose (Phase 3 — Central Feature Registry & Evolution Table Targeting):
--   1. إنشاء سجل الميزات المركزي (feature_definitions + kingdom_feature_entitlements)
--      مع فصل تام عن صلاحيات الوصول إلى بيانات اللاعبين الشخصية.
--   2. إضافة استهداف الممالك واللاعبين على public.evolution_tables وتطبيقها في RLS.
-- ============================================================================

BEGIN;

-- 1. جدول تعريفات الميزات المركزية
CREATE TABLE IF NOT EXISTS public.feature_definitions (
    feature_key TEXT PRIMARY KEY,
    display_name TEXT NOT NULL,
    description TEXT,
    is_globally_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    is_visible BOOLEAN NOT NULL DEFAULT TRUE,
    allowed_roles TEXT[] NOT NULL DEFAULT ARRAY['kingdom_owner', 'coordinator', 'player'],
    updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 2. جدول إتاحة الميزات لكل مملكة (أو لاعبين محددين داخل المملكة)
CREATE TABLE IF NOT EXISTS public.kingdom_feature_entitlements (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    feature_key TEXT NOT NULL REFERENCES public.feature_definitions(feature_key) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    is_visible BOOLEAN NOT NULL DEFAULT TRUE,
    allowed_roles TEXT[],
    target_player_ids UUID[],
    usage_quota INT,
    updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (feature_key, kingdom_id)
);

CREATE INDEX IF NOT EXISTS idx_kfe_kingdom ON public.kingdom_feature_entitlements(kingdom_id);
CREATE INDEX IF NOT EXISTS idx_kfe_feature ON public.kingdom_feature_entitlements(feature_key);

ALTER TABLE public.feature_definitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.kingdom_feature_entitlements ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "feature_definitions_select_auth" ON public.feature_definitions;
CREATE POLICY "feature_definitions_select_auth" ON public.feature_definitions
FOR SELECT TO authenticated
USING (true);

DROP POLICY IF EXISTS "feature_definitions_manage_owner" ON public.feature_definitions;
CREATE POLICY "feature_definitions_manage_owner" ON public.feature_definitions
FOR ALL TO authenticated
USING (public.is_system_owner(auth.uid()))
WITH CHECK (public.is_system_owner(auth.uid()));

DROP POLICY IF EXISTS "kfe_select_scoped" ON public.kingdom_feature_entitlements;
CREATE POLICY "kfe_select_scoped" ON public.kingdom_feature_entitlements
FOR SELECT TO authenticated
USING (
    public.is_system_owner(auth.uid())
    OR EXISTS (
        SELECT 1 FROM public.kingdom_memberships km
        WHERE km.kingdom_id = kingdom_feature_entitlements.kingdom_id
          AND km.user_id = auth.uid()
          AND km.membership_status = 'active'
    )
);

DROP POLICY IF EXISTS "kfe_manage_owner" ON public.kingdom_feature_entitlements;
CREATE POLICY "kfe_manage_owner" ON public.kingdom_feature_entitlements
FOR ALL TO authenticated
USING (public.is_system_owner(auth.uid()))
WITH CHECK (public.is_system_owner(auth.uid()));

-- بذور الميزات الأساسية المعتمدة
INSERT INTO public.feature_definitions (feature_key, display_name, description, is_globally_enabled, is_visible, allowed_roles)
VALUES
    ('war_of_kingdoms', 'حرب الممالك (War of Kingdoms)', 'إدارة حروب الممالك وإدخالات اللاعبين والمراجعة والتسوية', TRUE, TRUE, ARRAY['kingdom_owner','coordinator','player']),
    ('evolution_calculator', 'حاسبة جداول التطوير', 'حاسبات التطوير والجداول المنشورة من Owner', TRUE, TRUE, ARRAY['kingdom_owner','coordinator','player']),
    ('player_profile', 'ملف القلعة والمخزون', 'إدارة بيانات القلعة والموارد والتسريعات والجيش', TRUE, TRUE, ARRAY['player']),
    ('player_calculators', 'الحاسبات التكتيكية النقية', 'حاسبات التدريب والعلاج والمسيرات والوحوش ومحول التسريعات', TRUE, TRUE, ARRAY['kingdom_owner','coordinator','player']),
    ('coordinator_army', 'متابعة جيش المملكة', 'سجلات الجيوش المشتركة وطلبات المنسق', TRUE, TRUE, ARRAY['kingdom_owner','coordinator']),
    ('kingdom_invitations', 'إدارة دعوات المملكة', 'إنشاء وإلغاء أكواد الدعوة ضمن حصص المملكة', TRUE, TRUE, ARRAY['kingdom_owner'])
ON CONFLICT (feature_key) DO NOTHING;

-- 3. استهداف الممالك واللاعبين على جداول التطوير
ALTER TABLE public.evolution_tables
    ADD COLUMN IF NOT EXISTS target_kingdom_numbers INT[] DEFAULT NULL,
    ADD COLUMN IF NOT EXISTS target_player_ids TEXT[] DEFAULT NULL;

DROP POLICY IF EXISTS "evolution_tables_read_published" ON public.evolution_tables;
CREATE POLICY "evolution_tables_read_published" ON public.evolution_tables
FOR SELECT TO authenticated
USING (
    public.is_system_owner(auth.uid())
    OR (
        status = 'published'
        AND (
            target_kingdom_numbers IS NULL
            OR cardinality(target_kingdom_numbers) = 0
            OR EXISTS (
                SELECT 1
                FROM public.kingdom_memberships km
                JOIN public.kingdoms k ON k.id = km.kingdom_id
                WHERE km.user_id = auth.uid()
                  AND km.membership_status = 'active'
                  AND k.kingdom_number = ANY(evolution_tables.target_kingdom_numbers)
            )
        )
        AND (
            target_player_ids IS NULL
            OR cardinality(target_player_ids) = 0
            OR auth.uid()::text = ANY(evolution_tables.target_player_ids)
        )
    )
);

COMMIT;
