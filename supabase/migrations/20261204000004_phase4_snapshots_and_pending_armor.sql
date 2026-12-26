-- ============================================================================
-- Migration: 20261204000004_phase4_snapshots_and_pending_armor.sql
-- Purpose (Phase 4 — Inventory Snapshots & Pending Armor Conversions):
--   1. player_inventory_snapshots: لقطات زمنية خارج الحرب لحساب الزيادة/النقص/صافي التغير.
--   2. pending_armor_conversions: تدريع معلق يخصم النيزك والتسريعات فقط قبل الاعتماد.
-- ============================================================================

BEGIN;

CREATE TABLE IF NOT EXISTS public.player_inventory_snapshots (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    castle_uid TEXT NOT NULL,
    troops_total BIGINT NOT NULL DEFAULT 0 CHECK (troops_total >= 0),
    troops_breakdown JSONB NOT NULL DEFAULT '{}'::jsonb,
    resources_summary JSONB NOT NULL DEFAULT '{}'::jsonb,
    speedups_hours NUMERIC NOT NULL DEFAULT 0 CHECK (speedups_hours >= 0),
    recorded_at_utc TIMESTAMPTZ NOT NULL DEFAULT now(),
    note TEXT
);

CREATE INDEX IF NOT EXISTS idx_pis_user_time
    ON public.player_inventory_snapshots (user_id, recorded_at_utc DESC);

ALTER TABLE public.player_inventory_snapshots ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "pis_select_scoped" ON public.player_inventory_snapshots;
CREATE POLICY "pis_select_scoped" ON public.player_inventory_snapshots
FOR SELECT TO authenticated
USING (
    user_id = auth.uid()
    OR public.has_data_share_access(user_id, 'player_troops', 'view', NULL)
);

DROP POLICY IF EXISTS "pis_insert_own" ON public.player_inventory_snapshots;
CREATE POLICY "pis_insert_own" ON public.player_inventory_snapshots
FOR INSERT TO authenticated
WITH CHECK (user_id = auth.uid());

CREATE TABLE IF NOT EXISTS public.pending_armor_conversions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    troop_type TEXT NOT NULL CHECK (troop_type IN ('infantry', 'archers', 'cavalry', 'chariots')),
    units_count INT NOT NULL CHECK (units_count > 0),
    meteor_spent NUMERIC NOT NULL DEFAULT 0 CHECK (meteor_spent >= 0),
    speedup_hours_spent NUMERIC NOT NULL DEFAULT 0 CHECK (speedup_hours_spent >= 0),
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'cancelled')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    resolved_at TIMESTAMPTZ
);

ALTER TABLE public.pending_armor_conversions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "pac_manage_own" ON public.pending_armor_conversions;
CREATE POLICY "pac_manage_own" ON public.pending_armor_conversions
FOR ALL TO authenticated
USING (user_id = auth.uid())
WITH CHECK (user_id = auth.uid());

COMMIT;
