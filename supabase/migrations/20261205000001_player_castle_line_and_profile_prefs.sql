-- ============================================================================
-- Migration: 20261205000001_player_castle_line_and_profile_prefs.sql
-- Purpose (Forward-Only):
--   1. Add castle_line and extensible custom_fields JSONB to existing
--      public.player_castles table (no duplicate tables).
--   2. Store per-player profile display/multiplier/history preferences safely
--      inside custom_fields or existing player_castles row under owner RLS.
-- ============================================================================

BEGIN;

ALTER TABLE public.player_castles
    ADD COLUMN IF NOT EXISTS castle_line TEXT NOT NULL DEFAULT ''
    CHECK (castle_line IN ('', 'archers', 'infantry', 'dual'));

ALTER TABLE public.player_castles
    ADD COLUMN IF NOT EXISTS custom_fields JSONB NOT NULL DEFAULT '{}'::jsonb;

COMMIT;
