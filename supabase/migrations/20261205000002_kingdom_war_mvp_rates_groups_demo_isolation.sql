-- ============================================================================
-- Migration: 20261205000002_kingdom_war_mvp_rates_groups_demo_isolation.sql
-- Purpose (Forward-Only Kingdom War MVP Backend, Rates, Breakdown & Demo Isolation):
--   1. Create structured public.player_rates table (per-player training/healing rates)
--      with strict RLS and data_share_grants enforcement.
--   2. Extend war_snapshots (immutable baseline with in_castle/in_hospital/in_march
--      and kind/subtype breakdown) and war_entries (unchanged confirm, needs_review,
--      trained_added, healed_added, locations, breakdown).
--   3. Add meteor_safe / meteor_unsafe on player_castles (separate from pending_armor).
--   4. Add is_demo / demo_batch_id isolation columns + safe cleanup RPC that never
--      touches real (is_demo = FALSE) records.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. Structured Per-Player Training & Healing Rates (player_rates)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.player_rates (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    troop_kind TEXT NOT NULL CHECK (troop_kind IN ('infantry', 'archers', 'cavalry', 'chariots')),
    troop_subtype TEXT NOT NULL,
    training_time_sec NUMERIC NOT NULL DEFAULT 10 CHECK (training_time_sec >= 0),
    training_wheat NUMERIC NOT NULL DEFAULT 0 CHECK (training_wheat >= 0),
    training_wood NUMERIC NOT NULL DEFAULT 0 CHECK (training_wood >= 0),
    training_iron NUMERIC NOT NULL DEFAULT 0 CHECK (training_iron >= 0),
    training_silver NUMERIC NOT NULL DEFAULT 0 CHECK (training_silver >= 0),
    healing_time_sec NUMERIC NOT NULL DEFAULT 4 CHECK (healing_time_sec >= 0),
    healing_wheat NUMERIC NOT NULL DEFAULT 0 CHECK (healing_wheat >= 0),
    healing_wood NUMERIC NOT NULL DEFAULT 0 CHECK (healing_wood >= 0),
    healing_iron NUMERIC NOT NULL DEFAULT 0 CHECK (healing_iron >= 0),
    healing_silver NUMERIC NOT NULL DEFAULT 0 CHECK (healing_silver >= 0),
    power_per_unit NUMERIC NOT NULL DEFAULT 0 CHECK (power_per_unit >= 0),
    is_demo BOOLEAN NOT NULL DEFAULT FALSE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, kingdom_id, troop_kind, troop_subtype)
);

CREATE INDEX IF NOT EXISTS idx_player_rates_user_kingdom
    ON public.player_rates (user_id, kingdom_id);

ALTER TABLE public.player_rates ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "player_rates_manage_own" ON public.player_rates;
CREATE POLICY "player_rates_manage_own" ON public.player_rates
FOR ALL TO authenticated
USING (user_id = auth.uid())
WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "player_rates_select_shared" ON public.player_rates;
CREATE POLICY "player_rates_select_shared" ON public.player_rates
FOR SELECT TO authenticated
USING (
    public.has_kingdom_management_access(kingdom_id, 'view_player_profiles')
    AND public.has_data_share_access(user_id, 'player_troops', 'view', NULL)
);

-- ----------------------------------------------------------------------------
-- 2. Immutable War Baseline Snapshots & Structured War Entries
-- ----------------------------------------------------------------------------
ALTER TABLE public.war_snapshots
    ADD COLUMN IF NOT EXISTS in_castle BIGINT NOT NULL DEFAULT 0 CHECK (in_castle >= 0),
    ADD COLUMN IF NOT EXISTS in_hospital BIGINT NOT NULL DEFAULT 0 CHECK (in_hospital >= 0),
    ADD COLUMN IF NOT EXISTS in_march BIGINT NOT NULL DEFAULT 0 CHECK (in_march >= 0),
    ADD COLUMN IF NOT EXISTS army_by_kind_subtype JSONB NOT NULL DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS is_immutable BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS is_demo BOOLEAN NOT NULL DEFAULT FALSE;

CREATE OR REPLACE FUNCTION public.fn_prevent_immutable_war_snapshot_update()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    IF OLD.is_immutable = TRUE THEN
        RAISE EXCEPTION 'Baseline war snapshot is immutable and cannot be modified.';
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_prevent_immutable_war_snapshot_update ON public.war_snapshots;
CREATE TRIGGER trg_prevent_immutable_war_snapshot_update
BEFORE UPDATE ON public.war_snapshots
FOR EACH ROW
EXECUTE FUNCTION public.fn_prevent_immutable_war_snapshot_update();

ALTER TABLE public.war_entries
    ADD COLUMN IF NOT EXISTS in_castle BIGINT CHECK (in_castle IS NULL OR in_castle >= 0),
    ADD COLUMN IF NOT EXISTS in_hospital BIGINT CHECK (in_hospital IS NULL OR in_hospital >= 0),
    ADD COLUMN IF NOT EXISTS in_march BIGINT CHECK (in_march IS NULL OR in_march >= 0),
    ADD COLUMN IF NOT EXISTS trained_added BIGINT NOT NULL DEFAULT 0 CHECK (trained_added >= 0),
    ADD COLUMN IF NOT EXISTS healed_added BIGINT NOT NULL DEFAULT 0 CHECK (healed_added >= 0),
    ADD COLUMN IF NOT EXISTS is_unchanged_confirm BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS needs_review BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS review_note TEXT,
    ADD COLUMN IF NOT EXISTS army_breakdown JSONB NOT NULL DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS is_demo BOOLEAN NOT NULL DEFAULT FALSE;

CREATE INDEX IF NOT EXISTS idx_war_entries_war_interval_player
    ON public.war_entries (war_id, interval_number, player_id);

-- ----------------------------------------------------------------------------
-- 3. Meteor Safe / Unsafe Columns on player_castles (separate from pending_armor)
-- ----------------------------------------------------------------------------
ALTER TABLE public.player_castles
    ADD COLUMN IF NOT EXISTS meteor_safe NUMERIC NOT NULL DEFAULT 0 CHECK (meteor_safe >= 0),
    ADD COLUMN IF NOT EXISTS meteor_unsafe NUMERIC NOT NULL DEFAULT 0 CHECK (meteor_unsafe >= 0),
    ADD COLUMN IF NOT EXISTS is_demo BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.pending_armor_conversions
    ADD COLUMN IF NOT EXISTS is_demo BOOLEAN NOT NULL DEFAULT FALSE;

-- ----------------------------------------------------------------------------
-- 4. Demo Data Isolation (is_demo + demo_batch_id) & Safe Cleanup RPC
-- ----------------------------------------------------------------------------
ALTER TABLE public.kingdoms
    ADD COLUMN IF NOT EXISTS is_demo BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS demo_batch_id TEXT;

ALTER TABLE public.wars
    ADD COLUMN IF NOT EXISTS is_demo BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS demo_batch_id TEXT;

ALTER TABLE public.coordinator_player_groups
    ADD COLUMN IF NOT EXISTS is_demo BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS demo_batch_id TEXT;

ALTER TABLE public.player_inventory_snapshots
    ADD COLUMN IF NOT EXISTS is_demo BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS demo_batch_id TEXT;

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
BEGIN
    IF auth.uid() IS NULL OR (
        NOT public.is_system_owner()
        AND NOT EXISTS (
            SELECT 1 FROM public.user_roles
            WHERE user_id = auth.uid()
              AND role IN ('kingdom_owner', 'coordinator')
        )
    ) THEN
        RAISE EXCEPTION 'Unauthorized: only owner, kingdom_owner, or coordinator can clean demo batches.';
    END IF;

    IF p_batch_id IS NULL OR length(trim(p_batch_id)) = 0 THEN
        RAISE EXCEPTION 'Invalid demo batch id.';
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

REVOKE ALL ON FUNCTION public.cleanup_demo_kingdom_batch(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.cleanup_demo_kingdom_batch(TEXT) TO authenticated;

COMMIT;
