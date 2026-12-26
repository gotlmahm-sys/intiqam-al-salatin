-- ============================================================================
-- Migration: 20261225000004_phase5_groups_war_scope_and_assistant_rls.sql
-- Purpose (Forward-only — NOT applied to Live without owner approval):
--   1. Extend coordinator_player_groups with war_id, side_type, member_names_json.
--   2. Extend war_opponents_directory with opponent_uid and roster_group_name.
--   3. Update RLS on groups, custom tables, stat_templates, and opponent
--      tables to support delegated Assistant Coordinators via
--      public.has_kingdom_management_access(...) (Default Deny + Explicit Deny).
-- ============================================================================

BEGIN;

ALTER TABLE IF EXISTS public.coordinator_player_groups
    ADD COLUMN IF NOT EXISTS war_id TEXT REFERENCES public.wars(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS side_type TEXT NOT NULL DEFAULT 'kingdom'
        CHECK (side_type IN ('kingdom', 'opponent')),
    ADD COLUMN IF NOT EXISTS member_names_json JSONB NOT NULL DEFAULT '[]'::jsonb;

CREATE INDEX IF NOT EXISTS idx_cpg_kingdom_war
    ON public.coordinator_player_groups (kingdom_id, war_id);

ALTER TABLE IF EXISTS public.war_opponents_directory
    ADD COLUMN IF NOT EXISTS opponent_uid TEXT,
    ADD COLUMN IF NOT EXISTS roster_group_name TEXT DEFAULT 'قائمة الخصم الأساسية';

-- Update RLS to allow authorized Assistant Coordinators (edit_war_matrix / manage_opponent_data)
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
        SELECT 1 FROM public.coordinator_player_groups g
        WHERE g.id = group_id
          AND public.has_kingdom_management_access(g.kingdom_id, 'edit_war_matrix')
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.coordinator_player_groups g
        WHERE g.id = group_id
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
        SELECT 1 FROM public.war_opponents_directory d
        WHERE d.id = opponent_id
          AND public.has_kingdom_management_access(d.kingdom_id, 'manage_opponent_data')
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.war_opponents_directory d
        WHERE d.id = opponent_id
          AND public.has_kingdom_management_access(d.kingdom_id, 'manage_opponent_data')
    )
);

COMMIT;
