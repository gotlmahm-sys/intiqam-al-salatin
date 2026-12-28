-- ============================================================================
-- Migration: 20261228000003_phase1_contracts_and_consolidation.sql
-- Purpose:   Phase 1 foundational backend contract fixes (additive & safe).
--            Does NOT drop or alter any historical migrations.
-- Covers:
--   1. Harden confirm_return_v2 (REVOKE EXECUTE from PUBLIC/anon/authenticated)
--      per P1-05: war end must NOT automatically mutate player personal profile.
--   2. Fix get_unified_leaderboard_scoped column names (owner_user_id, canonical_value)
--      and enforce 3 participation levels only (legacy value_only -> none/hidden).
--   3. Fix get_scoped_kingdom_leaderboard to use kingdom_memberships/kingdoms
--      instead of non-existent profiles.kingdom_number, and map value_only -> hidden.
--   4. Fix user_display_preferences uniqueness when kingdom_number IS NULL.
--   5. Add composite leaderboard index on player_feature_values.
--   6. Tighten RLS on 2026-12-28 player-scoped tables for system owner isolation.
--   7. Add canonical table documentation comments (no destructive drops).
-- ============================================================================

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Disable unauthorized execution of confirm_return_v2 (P1-05)
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF to_regprocedure('public.confirm_return_v2(uuid,text,uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.confirm_return_v2(uuid, text, uuid)
      FROM PUBLIC, anon, authenticated;
  END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. Fix get_unified_leaderboard_scoped (owner_user_id, canonical_value, 3 levels)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_unified_leaderboard_scoped(
  p_kingdom_id uuid,
  p_feature_key text
)
RETURNS TABLE (
  rank_position integer,
  player_id uuid,
  display_name text,
  exposed_value numeric,
  is_value_hidden boolean,
  participation_level text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_caller uuid := auth.uid();
BEGIN
  IF v_caller IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  -- System owner is isolated from player field data
  IF public.is_system_owner(v_caller) THEN
    RAISE EXCEPTION 'System owner isolation: cannot query kingdom player leaderboard';
  END IF;

  -- Require active membership in the requested kingdom
  IF NOT EXISTS (
    SELECT 1
    FROM public.kingdom_memberships km
    WHERE km.kingdom_id = p_kingdom_id
      AND km.user_id = v_caller
      AND km.membership_status = 'active'
  ) THEN
    RAISE EXCEPTION 'Access denied: not an active member of this kingdom';
  END IF;

  RETURN QUERY
  WITH effective_candidates AS (
    SELECT
      pfv.owner_user_id AS uid,
      COALESCE(pr.display_name, 'لاعب') AS pname,
      pfv.canonical_value AS val,
      CASE
        WHEN pfp.visibility_level = 'rank_and_value' THEN 'rank_and_value'
        WHEN pfp.visibility_level = 'rank_only' THEN 'rank_only'
        -- Legacy value_only and any unknown/missing value map safely to none
        ELSE 'none'
      END AS p_level
    FROM public.player_feature_values pfv
    INNER JOIN public.kingdom_memberships km
      ON km.kingdom_id = p_kingdom_id
     AND km.user_id = pfv.owner_user_id
     AND km.membership_status = 'active'
    LEFT JOIN public.profiles pr
      ON pr.id = pfv.owner_user_id
    LEFT JOIN public.player_feature_privacy pfp
      ON pfp.user_id = pfv.owner_user_id
     AND pfp.kingdom_id = p_kingdom_id
     AND pfp.feature_key = p_feature_key
    WHERE pfv.kingdom_id = p_kingdom_id
      AND pfv.feature_key = p_feature_key
      AND pfv.context_type = 'general'
      AND pfv.canonical_value IS NOT NULL
  ),
  ranked AS (
    SELECT
      dense_rank() OVER (ORDER BY ec.val DESC)::integer AS r_pos,
      ec.uid,
      ec.pname,
      ec.val,
      ec.p_level
    FROM effective_candidates ec
    WHERE ec.p_level IN ('rank_only', 'rank_and_value')
  )
  SELECT
    r.r_pos,
    r.uid,
    r.pname,
    CASE WHEN r.p_level = 'rank_and_value' THEN r.val ELSE NULL END,
    (r.p_level = 'rank_only'),
    r.p_level
  FROM ranked r
  ORDER BY r.r_pos ASC, r.pname ASC;
END;
$$;

REVOKE ALL ON FUNCTION public.get_unified_leaderboard_scoped(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_unified_leaderboard_scoped(uuid, text) TO authenticated;

-- ---------------------------------------------------------------------------
-- 3. Fix get_scoped_kingdom_leaderboard (use kingdom_memberships, no profiles.kingdom_number)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_scoped_kingdom_leaderboard(
  p_kingdom_number integer,
  p_feature_key text
)
RETURNS TABLE (
  rank_position integer,
  player_id uuid,
  display_name text,
  exposed_value numeric,
  is_value_hidden boolean,
  recorded_at_utc timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_caller uuid := auth.uid();
  v_kingdom_id uuid;
BEGIN
  IF v_caller IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF public.is_system_owner(v_caller) THEN
    RAISE EXCEPTION 'System owner isolation: cannot query kingdom player leaderboard';
  END IF;

  SELECT k.id INTO v_kingdom_id
  FROM public.kingdoms k
  WHERE k.kingdom_number = p_kingdom_number
  LIMIT 1;

  IF v_kingdom_id IS NULL THEN
    RETURN;
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.kingdom_memberships km
    WHERE km.kingdom_id = v_kingdom_id
      AND km.user_id = v_caller
      AND km.membership_status = 'active'
  ) THEN
    RAISE EXCEPTION 'Access denied: not an active member of this kingdom';
  END IF;

  RETURN QUERY
  WITH latest_metrics AS (
    SELECT DISTINCT ON (pmh.user_id)
      pmh.user_id,
      pmh.value_numeric,
      pmh.recorded_at_utc
    FROM public.player_metric_history pmh
    WHERE pmh.kingdom_number = p_kingdom_number
      AND pmh.feature_key = p_feature_key
      AND pmh.value_numeric IS NOT NULL
    ORDER BY pmh.user_id, pmh.recorded_at_utc DESC
  ),
  eligible AS (
    SELECT
      lm.user_id,
      COALESCE(pr.display_name, 'لاعب') AS pname,
      lm.value_numeric,
      lm.recorded_at_utc,
      CASE
        WHEN pfp.visibility_level = 'rank_and_value' THEN 'rank_and_value'
        WHEN pfp.visibility_level = 'rank_only' THEN 'rank_only'
        ELSE 'none'
      END AS p_level
    FROM latest_metrics lm
    INNER JOIN public.kingdom_memberships km
      ON km.kingdom_id = v_kingdom_id
     AND km.user_id = lm.user_id
     AND km.membership_status = 'active'
    LEFT JOIN public.profiles pr
      ON pr.id = lm.user_id
    LEFT JOIN public.player_feature_privacy pfp
      ON pfp.user_id = lm.user_id
     AND pfp.kingdom_id = v_kingdom_id
     AND pfp.feature_key = p_feature_key
  ),
  ranked AS (
    SELECT
      dense_rank() OVER (ORDER BY e.value_numeric DESC)::integer AS r_pos,
      e.user_id,
      e.pname,
      e.value_numeric,
      e.p_level,
      e.recorded_at_utc
    FROM eligible e
    WHERE e.p_level IN ('rank_only', 'rank_and_value')
  )
  SELECT
    r.r_pos,
    r.user_id,
    r.pname,
    CASE WHEN r.p_level = 'rank_and_value' THEN r.value_numeric ELSE NULL END,
    (r.p_level = 'rank_only'),
    r.recorded_at_utc
  FROM ranked r
  ORDER BY r.r_pos ASC, r.pname ASC;
END;
$$;

REVOKE ALL ON FUNCTION public.get_scoped_kingdom_leaderboard(integer, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_scoped_kingdom_leaderboard(integer, text) TO authenticated;

-- ---------------------------------------------------------------------------
-- 4. Fix user_display_preferences uniqueness when kingdom_number IS NULL
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF to_regclass('public.user_display_preferences') IS NOT NULL THEN
    CREATE UNIQUE INDEX IF NOT EXISTS uq_user_display_prefs_null_kingdom
      ON public.user_display_preferences (user_id, tab_key)
      WHERE kingdom_number IS NULL;
  END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- 5. Composite leaderboard index on player_feature_values
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF to_regclass('public.player_feature_values') IS NOT NULL THEN
    CREATE INDEX IF NOT EXISTS idx_pfv_kingdom_feature_leaderboard
      ON public.player_feature_values (kingdom_id, feature_key, context_type, war_id, canonical_value DESC);
  END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- 6. Tighten RLS with restrictive system-owner isolation on 2026-12-28 tables
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_tbl text;
  v_tables text[] := ARRAY[
    'player_army_storage',
    'player_army_tents',
    'player_metric_history',
    'player_feature_permissions',
    'user_display_preferences',
    'player_march_counts',
    'player_protection_timers'
  ];
BEGIN
  FOREACH v_tbl IN ARRAY v_tables LOOP
    IF to_regclass('public.' || v_tbl) IS NOT NULL THEN
      EXECUTE format('DROP POLICY IF EXISTS phase1_owner_isolation ON public.%I', v_tbl);
      EXECUTE format(
        'CREATE POLICY phase1_owner_isolation ON public.%I AS RESTRICTIVE FOR ALL TO authenticated USING (NOT public.is_system_owner(auth.uid())) WITH CHECK (NOT public.is_system_owner(auth.uid()))',
        v_tbl
      );
    END IF;
  END LOOP;
END;
$$;

-- ---------------------------------------------------------------------------
-- 7. Canonical source-of-truth comments (non-destructive consolidation)
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF to_regclass('public.player_feature_privacy') IS NOT NULL THEN
    COMMENT ON TABLE public.player_feature_privacy IS 'CANONICAL (P1-11): Primary source of truth for per-player per-feature privacy and leaderboard visibility (none|rank_only|rank_and_value).';
  END IF;
  IF to_regclass('public.coordinator_player_groups') IS NOT NULL THEN
    COMMENT ON TABLE public.coordinator_player_groups IS 'CANONICAL (P1-11): Primary source of truth for persistent coordinator player groups.';
  END IF;
  IF to_regclass('public.coordinator_custom_tables') IS NOT NULL THEN
    COMMENT ON TABLE public.coordinator_custom_tables IS 'CANONICAL (P1-11): Primary source of truth for coordinator custom table templates.';
  END IF;
  IF to_regclass('public.war_settlements') IS NOT NULL THEN
    COMMENT ON TABLE public.war_settlements IS 'CANONICAL (P1-11): Primary war settlement record (no automatic personal profile mutation per P1-05).';
  END IF;
END;
$$;

COMMIT;
