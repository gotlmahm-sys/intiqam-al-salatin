-- ============================================================================
-- Migration: 20261206000007_glory_coins_and_war_healing_rates.sql
-- Purpose (Forward-Only):
--   1. Add glory_coins column to public.player_castles for Glory War healing.
--   2. Add war_type (legendary | cloud | pyramid | desert | glory | standard)
--      and healing_glory_coins to public.player_rates, updating uniqueness key.
-- ============================================================================

BEGIN;

ALTER TABLE public.player_castles
  ADD COLUMN IF NOT EXISTS glory_coins NUMERIC NOT NULL DEFAULT 0 CHECK (glory_coins >= 0);

ALTER TABLE public.player_rates
  ADD COLUMN IF NOT EXISTS war_type TEXT NOT NULL DEFAULT 'standard'
    CHECK (war_type IN ('standard', 'legendary', 'cloud', 'pyramid', 'desert', 'glory')),
  ADD COLUMN IF NOT EXISTS healing_glory_coins NUMERIC NOT NULL DEFAULT 0
    CHECK (healing_glory_coins >= 0);

ALTER TABLE public.player_rates
  DROP CONSTRAINT IF EXISTS player_rates_user_id_kingdom_id_troop_kind_troop_subtype_key;

CREATE UNIQUE INDEX IF NOT EXISTS uq_player_rates_user_kingdom_troop_war
  ON public.player_rates (user_id, kingdom_id, troop_kind, troop_subtype, war_type);

COMMIT;
