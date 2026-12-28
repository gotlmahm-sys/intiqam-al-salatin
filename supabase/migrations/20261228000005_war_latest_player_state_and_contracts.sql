-- ============================================================================
-- Migration: 20261228000005_war_latest_player_state_and_contracts.sql
-- Purpose:   Phase 3 War Core projection table `war_latest_player_state`
--            for O(300) coordinator reads without scanning full history.
--            Does NOT touch historical migrations or re-enable confirm_return_v2.
-- ============================================================================

BEGIN;

CREATE TABLE IF NOT EXISTS public.war_latest_player_state (
  war_id text NOT NULL REFERENCES public.wars(id) ON DELETE CASCADE,
  player_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  kingdom_id uuid REFERENCES public.kingdoms(id) ON DELETE SET NULL,
  latest_entry_id text,
  latest_interval_number integer,
  available_army_total numeric,
  last_updated_at_utc timestamptz NOT NULL DEFAULT now(),
  is_confirmed_unchanged boolean NOT NULL DEFAULT false,
  data_completeness_pct numeric,
  entry_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  PRIMARY KEY (war_id, player_id)
);

CREATE INDEX IF NOT EXISTS idx_war_latest_state_war_updated
  ON public.war_latest_player_state (war_id, last_updated_at_utc DESC);

CREATE INDEX IF NOT EXISTS idx_war_latest_state_kingdom_war
  ON public.war_latest_player_state (kingdom_id, war_id);

-- Trigger function to keep war_latest_player_state consistent with war_entries
CREATE OR REPLACE FUNCTION public.fn_sync_war_latest_player_state()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_kingdom_id uuid;
  v_updated timestamptz;
BEGIN
  SELECT w.kingdom_id INTO v_kingdom_id
  FROM public.wars w
  WHERE w.id = NEW.war_id;

  v_updated := COALESCE(NEW.updated_at, NEW.created_at, now());

  INSERT INTO public.war_latest_player_state (
    war_id,
    player_id,
    kingdom_id,
    latest_entry_id,
    latest_interval_number,
    last_updated_at_utc,
    entry_payload
  )
  VALUES (
    NEW.war_id,
    NEW.player_id,
    v_kingdom_id,
    NEW.id::text,
    NEW.interval_number,
    v_updated,
    to_jsonb(NEW)
  )
  ON CONFLICT (war_id, player_id) DO UPDATE
  SET
    kingdom_id = EXCLUDED.kingdom_id,
    latest_entry_id = EXCLUDED.latest_entry_id,
    latest_interval_number = EXCLUDED.latest_interval_number,
    last_updated_at_utc = EXCLUDED.last_updated_at_utc,
    entry_payload = EXCLUDED.entry_payload
  WHERE EXCLUDED.last_updated_at_utc >= public.war_latest_player_state.last_updated_at_utc;

  RETURN NEW;
END;
$$;

DO $$
BEGIN
  IF to_regclass('public.war_entries') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS trg_sync_war_latest_player_state ON public.war_entries;
    CREATE TRIGGER trg_sync_war_latest_player_state
      AFTER INSERT OR UPDATE ON public.war_entries
      FOR EACH ROW
      EXECUTE FUNCTION public.fn_sync_war_latest_player_state();
  END IF;
END;
$$;

ALTER TABLE public.war_latest_player_state ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS war_latest_state_owner_isolation ON public.war_latest_player_state;
CREATE POLICY war_latest_state_owner_isolation
  ON public.war_latest_player_state
  AS RESTRICTIVE
  FOR ALL
  TO authenticated
  USING (NOT public.is_system_owner(auth.uid()))
  WITH CHECK (NOT public.is_system_owner(auth.uid()));

DROP POLICY IF EXISTS war_latest_state_read_authorized ON public.war_latest_player_state;
CREATE POLICY war_latest_state_read_authorized
  ON public.war_latest_player_state
  FOR SELECT
  TO authenticated
  USING (
    player_id = auth.uid()
    OR (
      kingdom_id IS NOT NULL
      AND EXISTS (
        SELECT 1
        FROM public.kingdom_memberships km
        WHERE km.kingdom_id = war_latest_player_state.kingdom_id
          AND km.user_id = auth.uid()
          AND km.membership_status = 'active'
      )
      AND EXISTS (
        SELECT 1
        FROM public.user_roles ur
        WHERE ur.user_id = auth.uid()
          AND ur.role IN ('kingdom_owner', 'coordinator', 'assistant_coordinator')
          AND (ur.scope_kingdom_id IS NULL OR ur.scope_kingdom_id = war_latest_player_state.kingdom_id)
      )
    )
  );

COMMENT ON TABLE public.war_latest_player_state IS
  'Phase 3 projection table keeping latest per-player war state for fast 300-player reads without mutating personal player_castles.';

COMMIT;
