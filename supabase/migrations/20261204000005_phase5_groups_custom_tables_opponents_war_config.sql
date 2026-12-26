-- ============================================================================
-- Migration: 20261204000005_phase5_groups_custom_tables_opponents_war_config.sql
-- Purpose (Phase 5 — Groups, Custom Tables, Opponents & War Config):
--   1. coordinator_player_groups + coordinator_group_members (بدون UUID[]).
--   2. stat_templates + coordinator_custom_tables (تقرأ من مصادر الحقيقة عبر RLS).
--   3. war_opponents_directory + war_opponent_entries.
--   4. إضافة war_config JSONB إلى public.wars بقيم حرب الممالك المعتمدة.
-- ============================================================================

BEGIN;

-- 1. توسيع wars بـ war_config
ALTER TABLE public.wars
    ADD COLUMN IF NOT EXISTS war_config JSONB NOT NULL DEFAULT '{
        "duration_hours": 8,
        "castle_lock_hours": 5,
        "deposition_hours": 3,
        "super_duration_hours": 1,
        "super_cooldown_hours": 16,
        "traits_count": 15,
        "traits_reset_utc": "00:00"
    }'::jsonb;

-- 2. مجموعات اللاعبين للمنسق (علاقة نظيفة بدون مصفوفات UUID[])
CREATE TABLE IF NOT EXISTS public.coordinator_player_groups (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    coordinator_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    description TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.coordinator_group_members (
    group_id UUID NOT NULL REFERENCES public.coordinator_player_groups(id) ON DELETE CASCADE,
    player_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    added_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (group_id, player_user_id)
);

ALTER TABLE public.coordinator_player_groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.coordinator_group_members ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "cpg_manage_coordinator" ON public.coordinator_player_groups;
CREATE POLICY "cpg_manage_coordinator" ON public.coordinator_player_groups
FOR ALL TO authenticated
USING (public.has_role('coordinator', kingdom_id, auth.uid()))
WITH CHECK (public.has_role('coordinator', kingdom_id, auth.uid()));

DROP POLICY IF EXISTS "cgm_manage_coordinator" ON public.coordinator_group_members;
CREATE POLICY "cgm_manage_coordinator" ON public.coordinator_group_members
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.coordinator_player_groups g
        WHERE g.id = group_id
          AND public.has_role('coordinator', g.kingdom_id, auth.uid())
    )
);

-- 3. قوالب الإحصائيات والجداول المخصصة (stat_templates + coordinator_custom_tables)
CREATE TABLE IF NOT EXISTS public.stat_templates (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    created_by UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    metric_keys TEXT[] NOT NULL DEFAULT ARRAY['combat_power'],
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.coordinator_custom_tables (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    coordinator_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    group_id UUID REFERENCES public.coordinator_player_groups(id) ON DELETE SET NULL,
    template_id UUID REFERENCES public.stat_templates(id) ON DELETE SET NULL,
    title TEXT NOT NULL,
    metric_keys TEXT[] NOT NULL DEFAULT ARRAY['combat_power'],
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.stat_templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.coordinator_custom_tables ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "st_manage_coordinator" ON public.stat_templates;
CREATE POLICY "st_manage_coordinator" ON public.stat_templates
FOR ALL TO authenticated
USING (public.has_role('coordinator', kingdom_id, auth.uid()))
WITH CHECK (public.has_role('coordinator', kingdom_id, auth.uid()));

DROP POLICY IF EXISTS "cct_manage_coordinator" ON public.coordinator_custom_tables;
CREATE POLICY "cct_manage_coordinator" ON public.coordinator_custom_tables
FOR ALL TO authenticated
USING (public.has_role('coordinator', kingdom_id, auth.uid()))
WITH CHECK (public.has_role('coordinator', kingdom_id, auth.uid()));

-- 4. دليل الخصوم الثابت + بياناتهم لكل حرب
CREATE TABLE IF NOT EXISTS public.war_opponents_directory (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    opponent_kingdom_number INT NOT NULL,
    alliance_tag TEXT,
    display_name TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.war_opponent_entries (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    war_id TEXT NOT NULL REFERENCES public.wars(id) ON DELETE CASCADE,
    opponent_id UUID NOT NULL REFERENCES public.war_opponents_directory(id) ON DELETE CASCADE,
    estimated_power NUMERIC,
    dominant_troop_type TEXT,
    source TEXT NOT NULL DEFAULT 'scouting',
    recorded_at_utc TIMESTAMPTZ NOT NULL DEFAULT now(),
    confidence TEXT NOT NULL DEFAULT 'estimated' CHECK (confidence IN ('confirmed', 'estimated', 'unknown')),
    notes TEXT
);

ALTER TABLE public.war_opponents_directory ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.war_opponent_entries ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "wod_manage_coordinator" ON public.war_opponents_directory;
CREATE POLICY "wod_manage_coordinator" ON public.war_opponents_directory
FOR ALL TO authenticated
USING (public.has_role('coordinator', kingdom_id, auth.uid()))
WITH CHECK (public.has_role('coordinator', kingdom_id, auth.uid()));

DROP POLICY IF EXISTS "woe_manage_coordinator" ON public.war_opponent_entries;
CREATE POLICY "woe_manage_coordinator" ON public.war_opponent_entries
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = war_id
          AND public.has_role('coordinator', w.kingdom_id, auth.uid())
    )
);

COMMIT;
