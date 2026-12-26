-- ============================================================================
-- Migration: 20261206000008_war_tables_reveal_and_config.sql
-- Purpose (Forward-Only):
--   Add tables_reveal_at_utc, feature_keys, march_allowed_roles, and
--   march_default_minutes to public.wars for unified war table scheduling
--   and enemy march permissions.
-- ============================================================================

BEGIN;

ALTER TABLE public.wars
  ADD COLUMN IF NOT EXISTS tables_reveal_at_utc TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS feature_keys JSONB NOT NULL DEFAULT '["player_troops","player_resources","player_speedups"]'::jsonb,
  ADD COLUMN IF NOT EXISTS march_allowed_roles JSONB NOT NULL DEFAULT '["coordinator","assistant_coordinator","assistant_kingdom"]'::jsonb,
  ADD COLUMN IF NOT EXISTS march_default_minutes INT NOT NULL DEFAULT 5 CHECK (march_default_minutes > 0);

COMMIT;
