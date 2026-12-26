-- ============================================================================
-- Migration: 20261205000004_dynamic_tables_opponent_history_and_analytics.sql
-- Purpose (Phase 4 & 5 — Dynamic War Tables, Opponent Append-Only History,
--          Conflict Detection, Player-Opponent Links & Column Permissions):
--   1. Extend coordinator_custom_tables with war_id, table_type, group_id,
--      columns_json (Feature Registry driven), and column_permissions_json.
--   2. Extend war_opponent_entries for Append-Only history, deterministic
--      ordering (recorded_at_utc DESC, entry_seq DESC, id DESC), multiplier
--      preservation (raw_input_value, applied_multiplier, canonical_value,
--      canonical_unit), conflict detection, and correction lineage.
--   3. Create war_player_opponent_links for direct Kingdom-Player vs Opponent
--      comparisons.
--   4. Enforce Append-Only immutability on war_opponent_entries and provide
--      deterministic RPC submit_opponent_cell_entry().
-- ============================================================================

BEGIN;

-- 1. Extend coordinator_custom_tables
ALTER TABLE public.coordinator_custom_tables
    ADD COLUMN IF NOT EXISTS war_id TEXT REFERENCES public.wars(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS table_type TEXT NOT NULL DEFAULT 'kingdom'
        CHECK (table_type IN ('kingdom', 'opponent', 'comparison')),
    ADD COLUMN IF NOT EXISTS group_id UUID REFERENCES public.coordinator_player_groups(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS columns_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS column_permissions_json JSONB NOT NULL DEFAULT '{}'::jsonb;

-- 2. Extend stat_templates with war_type, folder_name, comparison_mode
ALTER TABLE public.stat_templates
    ADD COLUMN IF NOT EXISTS war_type TEXT NOT NULL DEFAULT 'kingdom_war',
    ADD COLUMN IF NOT EXISTS folder_name TEXT NOT NULL DEFAULT 'عام',
    ADD COLUMN IF NOT EXISTS comparison_mode TEXT NOT NULL DEFAULT 'none'
        CHECK (comparison_mode IN ('none', 'player_vs_player', 'player_vs_group', 'group_vs_player', 'group_vs_group', 'kingdom_vs_opponent'));

-- 3. Extend war_opponent_entries for Append-Only + Multiplier Preservation + Conflicts
ALTER TABLE public.war_opponent_entries
    ADD COLUMN IF NOT EXISTS entry_seq BIGSERIAL NOT NULL,
    ADD COLUMN IF NOT EXISTS table_id UUID REFERENCES public.coordinator_custom_tables(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS column_id TEXT NOT NULL DEFAULT 'default',
    ADD COLUMN IF NOT EXISTS feature_key TEXT REFERENCES public.feature_definitions(feature_key) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS scope_key TEXT NOT NULL DEFAULT 'all',
    ADD COLUMN IF NOT EXISTS raw_input_value NUMERIC NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS applied_multiplier NUMERIC NOT NULL DEFAULT 1,
    ADD COLUMN IF NOT EXISTS canonical_value NUMERIC NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS canonical_unit TEXT NOT NULL DEFAULT 'unit',
    ADD COLUMN IF NOT EXISTS entry_kind TEXT NOT NULL DEFAULT 'original'
        CHECK (entry_kind IN ('original', 'correction')),
    ADD COLUMN IF NOT EXISTS supersedes_entry_id UUID REFERENCES public.war_opponent_entries(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS review_status TEXT NOT NULL DEFAULT 'approved'
        CHECK (review_status IN ('pending', 'approved', 'conflict')),
    ADD COLUMN IF NOT EXISTS actor_user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS recorded_at_utc TIMESTAMPTZ NOT NULL DEFAULT now();

CREATE INDEX IF NOT EXISTS idx_woe_deterministic_order
    ON public.war_opponent_entries (opponent_id, column_id, recorded_at_utc DESC, entry_seq DESC, id DESC);

-- 4. Kingdom Player <-> Opponent Link Table
CREATE TABLE IF NOT EXISTS public.war_player_opponent_links (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    war_id TEXT NOT NULL REFERENCES public.wars(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    kingdom_player_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    opponent_id UUID NOT NULL REFERENCES public.war_opponents_directory(id) ON DELETE CASCADE,
    created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (war_id, kingdom_player_id, opponent_id)
);

ALTER TABLE public.war_player_opponent_links ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "wpol_manage_coordinator" ON public.war_player_opponent_links;
CREATE POLICY "wpol_manage_coordinator" ON public.war_player_opponent_links
FOR ALL TO authenticated
USING (public.has_kingdom_management_access(kingdom_id, 'edit_war_matrix'))
WITH CHECK (public.has_kingdom_management_access(kingdom_id, 'edit_war_matrix'));

-- 5. Append-Only guard on war_opponent_entries (allows review_status update only by manager)
CREATE OR REPLACE FUNCTION public.fn_guard_opponent_entry_history()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'war_opponent_entries is append-only and cannot be deleted.';
    END IF;
    IF TG_OP = 'UPDATE' THEN
        IF OLD.raw_input_value IS DISTINCT FROM NEW.raw_input_value
           OR OLD.applied_multiplier IS DISTINCT FROM NEW.applied_multiplier
           OR OLD.canonical_value IS DISTINCT FROM NEW.canonical_value
           OR OLD.actor_user_id IS DISTINCT FROM NEW.actor_user_id THEN
            RAISE EXCEPTION 'Historical values in war_opponent_entries are immutable; insert a correction entry instead.';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_opponent_entry_history ON public.war_opponent_entries;
CREATE TRIGGER trg_guard_opponent_entry_history
BEFORE UPDATE OR DELETE ON public.war_opponent_entries
FOR EACH ROW EXECUTE FUNCTION public.fn_guard_opponent_entry_history();

-- 6. Server-derived Opponent Entry Submission RPC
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
    v_feat RECORD;
    v_canonical NUMERIC;
    v_recent RECORD;
    v_has_conflict BOOLEAN := FALSE;
    v_review_status TEXT := 'approved';
    v_new_id UUID;
BEGIN
    v_actor := auth.uid();
    IF v_actor IS NULL THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT * INTO v_dir FROM public.war_opponents_directory WHERE id = p_opponent_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Opponent not found';
    END IF;

    IF NOT public.has_kingdom_management_access(v_dir.kingdom_id, 'manage_opponent_data') THEN
        RAISE EXCEPTION 'Forbidden: lacks opponent data permission';
    END IF;

    SELECT * INTO v_feat FROM public.feature_definitions WHERE feature_key = p_feature_key;
    v_canonical := p_raw_input_value * p_applied_multiplier;

    -- Check conflict with another actor within p_conflict_window_seconds
    SELECT * INTO v_recent
    FROM public.war_opponent_entries
    WHERE opponent_id = p_opponent_id
      AND column_id = p_column_id
      AND recorded_at_utc >= (now() - make_interval(secs => p_conflict_window_seconds))
    ORDER BY recorded_at_utc DESC, entry_seq DESC, id DESC
    LIMIT 1;

    IF FOUND AND v_recent.actor_user_id IS DISTINCT FROM v_actor AND v_recent.canonical_value IS DISTINCT FROM v_canonical THEN
        v_has_conflict := TRUE;
        v_review_status := 'conflict';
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
        'canonical_value', v_canonical,
        'has_conflict', v_has_conflict,
        'review_status', v_review_status
    );
END;
$$;

REVOKE ALL ON FUNCTION public.submit_opponent_cell_entry(TEXT, UUID, UUID, TEXT, TEXT, TEXT, NUMERIC, NUMERIC, TEXT, UUID, INT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.submit_opponent_cell_entry(TEXT, UUID, UUID, TEXT, TEXT, TEXT, NUMERIC, NUMERIC, TEXT, UUID, INT) TO authenticated;

COMMIT;
